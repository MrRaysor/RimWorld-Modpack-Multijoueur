<#
Fonctions communes à publier.ps1 (Raysor) et installer.ps1 (amis). Se charge après « controle.ps1 -Bibliotheque », qui apporte Dire,
Lire-About, Lire-Liste, Trouver-Bibliotheques et la liste des réglages personnels.
Repris de l'ancien outil du groupe : dossier du jeu, registre de Steam, versions publiées, mods en double, retéléchargement.
#>
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem
Add-Type -ReferencedAssemblies System.IO.Compression, System.IO.Compression.FileSystem -TypeDefinition @'
using System; using System.Collections.Generic; using System.IO; using System.IO.Compression; using System.Security.Cryptography; using System.Text; using System.Text.RegularExpressions;
public static class PaquetMod {
    static string Hexa(byte[] b) { var s = new StringBuilder(); foreach (var x in b) s.Append(x.ToString("x2")); return s.ToString(); }
    // Ni sources, ni symboles, ni dépôt git, ni rapports d'essai.
    static bool Exclu(string rel) {
        foreach (var p in rel.Split('/')) { var q = p.ToLowerInvariant(); if (q == "source" || q == "obj" || q.StartsWith(".git") || q == ".vs") return true; }
        var f = rel.ToLowerInvariant(); return f.EndsWith(".pdb") || f.EndsWith(".deps.json") || f.Contains("testreport");
    }
    static List<string> Lister(string racine, bool filtre) {
        racine = Path.GetFullPath(racine).TrimEnd('\\'); var l = new List<string>();
        foreach (var f in Directory.GetFiles(racine, "*", SearchOption.AllDirectories)) { var r = f.Substring(racine.Length + 1).Replace('\\', '/'); if (!filtre || !Exclu(r)) l.Add(r); }
        l.Sort(StringComparer.Ordinal); return l;
    }
    // { nombre de fichiers, octets, empreinte rapide (noms, tailles, contenu des .dll et .xml), empreinte complète (tout le contenu) ou "" }
    public static string[] Empreinte(string racine, bool filtre, bool complete) {
        var a = new StringBuilder(); var b = new StringBuilder(); long octets = 0; var l = Lister(racine, filtre);
        using (var h = SHA256.Create()) {
            foreach (var r in l) {
                var p = Path.Combine(racine, r.Replace('/', '\\')); long n = new FileInfo(p).Length; octets += n; var m = r.ToLowerInvariant(); string e = null;
                bool lu = m.EndsWith(".dll") || m.EndsWith(".xml");
                if (complete || lu) e = Hexa(h.ComputeHash(File.ReadAllBytes(p)));
                a.Append(m).Append(':').Append(n).Append(':').Append(lu ? e : "").Append('\n'); if (complete) b.Append(m).Append(':').Append(e).Append('\n');
            }
            return new[] { l.Count.ToString(), octets.ToString(), Hexa(h.ComputeHash(Encoding.UTF8.GetBytes(a.ToString()))), complete ? Hexa(h.ComputeHash(Encoding.UTF8.GetBytes(b.ToString()))) : "" };
        }
    }
    public static void Zipper(string racine, string dossier, string zip) {
        using (var z = ZipFile.Open(zip, ZipArchiveMode.Create)) foreach (var r in Lister(racine, true)) {
            var x = Path.GetExtension(r).ToLowerInvariant(); bool deja = x == ".png" || x == ".jpg" || x == ".ogg" || x == ".mp3";
            var e = z.CreateEntry(dossier + "/" + r, deja ? CompressionLevel.NoCompression : CompressionLevel.Optimal);
            e.LastWriteTime = new DateTimeOffset(2020, 1, 1, 0, 0, 0, TimeSpan.Zero);
            var o = File.ReadAllBytes(Path.Combine(racine, r.Replace('/', '\\'))); using (var s = e.Open()) s.Write(o, 0, o.Length);
        }
    }
    // Extraction à plusieurs : 22 000 petits fichiers prenaient une minute et demie. Les noms ont été contrôlés par Verifier.
    public static void Extraire(string zip, string dest) {
        System.Threading.Tasks.Parallel.For(0, 6, k => {
            using (var z = ZipFile.OpenRead(zip)) for (int i = k; i < z.Entries.Count; i += 6) {
                var e = z.Entries[i]; if (e.FullName.EndsWith("/")) continue;
                var p = Path.Combine(dest, e.FullName.Replace('/', '\\')); Directory.CreateDirectory(Path.GetDirectoryName(p));
                using (var s = e.Open()) using (var f = new FileStream(p, FileMode.CreateNew, FileAccess.Write)) s.CopyTo(f);
            }
        });
    }
    // Refuse une archive dont une entrée sortirait du dossier attendu ; retourne "" si tout va bien.
    public static string Verifier(string zip, string dossier) {
        using (var z = ZipFile.OpenRead(zip)) foreach (var e in z.Entries) {
            var n = e.FullName.Replace('\\', '/');
            if (!n.StartsWith(dossier + "/", StringComparison.Ordinal) || n.Contains("../") || n.Contains(":")) return n;
        }
        return "";
    }
    static readonly Regex Prive = new Regex(@"[A-Za-z]:\\+(Users|Documents|ProjetsPerso|Program Files)[^\x00-\x1f""<>|]{0,120}|7656119\d{10}|[\w.]+@(gmail|outlook|hotmail|yahoo|live|free|orange)\.\w+", RegexOptions.IgnoreCase | RegexOptions.Compiled);
    // Fichiers à livrer qui contiennent un chemin de ce PC, un identifiant Steam ou une adresse : "fichier : extrait".
    public static string[] Fuites(string racine) {
        var l = new List<string>(); var latin = Encoding.GetEncoding(28591);
        foreach (var r in Lister(racine, true)) {
            var x = Path.GetExtension(r).ToLowerInvariant(); if (x == ".png" || x == ".jpg" || x == ".ogg" || x == ".mp3" || x == ".wav" || x == ".dds") continue;
            var o = File.ReadAllBytes(Path.Combine(racine, r.Replace('/', '\\'))); var m = Prive.Match(latin.GetString(o));
            if (!m.Success && x == ".dll") { m = Prive.Match(Encoding.Unicode.GetString(o)); if (!m.Success && o.Length > 1) m = Prive.Match(Encoding.Unicode.GetString(o, 1, o.Length - 1)); }
            if (m.Success) l.Add(r + " : " + m.Value);
        }
        return l.ToArray();
    }
}
'@

function Trouver-Jeu([string[]]$Bibs) {
    foreach ($b in $Bibs) {
        $nom = 'RimWorld'; $acf = Join-Path $b 'steamapps\appmanifest_294100.acf'
        if (Test-Path -LiteralPath $acf) { $m = [regex]::Match([IO.File]::ReadAllText($acf), '"installdir"\s+"([^"]+)"'); if ($m.Success) { $nom = $m.Groups[1].Value } }
        $p = Join-Path $b "steamapps\common\$nom"
        if (Test-DossierJeu $p) { return $p }
    }
    return ''
}
function Test-DossierJeu([string]$Dossier) { return [bool]$Dossier -and (Test-Path -LiteralPath (Join-Path $Dossier 'Version.txt')) -and (Test-Path -LiteralPath (Join-Path $Dossier 'Data\Core\About\About.xml')) }

# Un jeu lancé depuis CE dossier. Un RimWorld dont Windows cache le chemin (lancé en administrateur) compte aussi : dans le doute, on s'arrête.
function Test-JeuOuvert([string]$Dossier) {
    $debut = $Dossier.TrimEnd('\') + '\'
    return [bool](Get-Process -ErrorAction SilentlyContinue | Where-Object { if ($_.Path) { $_.Path.StartsWith($debut, [StringComparison]::OrdinalIgnoreCase) } else { $_.Name -like 'RimWorld*' } })
}

# Ce que Steam a noté pour chaque mod du Workshop installé dans une bibliothèque : version du contenu (manifest) et date.
function Lire-Registre([string]$Bib) {
    $r = @{}; $acf = Join-Path $Bib 'steamapps\workshop\appworkshop_294100.acf'
    if (-not (Test-Path -LiteralPath $acf)) { return $r }
    $bloc = [regex]::Match([IO.File]::ReadAllText($acf), '"WorkshopItemsInstalled"\s*\{((?:[^{}]|\{[^{}]*\})*)\}').Groups[1].Value
    foreach ($m in [regex]::Matches($bloc, '"(\d+)"\s*\{([^{}]*)\}')) { $r[$m.Groups[1].Value] = [regex]::Match($m.Groups[2].Value, '"manifest"\s+"(-?\d+)"').Groups[1].Value }
    return $r
}

# Mods que ce PC peut charger : jeu et DLC, dossier Mods (toutes les copies), Workshop (toutes les bibliothèques), registre de Steam.
function Faire-Inventaire([string]$DossierJeu, [string[]]$Bibs) {
    $inv = @{ officiels = @{}; locaux = @{}; atelier = @{}; parId = @{}; registre = @{} }
    foreach ($d in [IO.Directory]::GetDirectories((Join-Path $DossierJeu 'Data'))) { $a = Lire-About $d; if ($a) { $inv.officiels[$a.id] = $a.nom } }
    $mods = Join-Path $DossierJeu 'Mods'
    if (Test-Path -LiteralPath $mods) {
        foreach ($d in (New-Object IO.DirectoryInfo $mods).GetDirectories()) {
            $a = Lire-About $d.FullName; if (-not $a) { continue }
            $lien = ''   # numéro Workshop si ce dossier est un lien vers une bibliothèque Steam (RimSort en crée)
            $estLien = [bool]($d.Attributes -band [IO.FileAttributes]::ReparsePoint)
            if ($estLien) { $m = [regex]::Match([string]@((Get-Item -LiteralPath $d.FullName -Force).Target)[0], '\\294100\\(\d+)\\?$'); if ($m.Success) { $lien = $m.Groups[1].Value } }
            if (-not $inv.locaux.ContainsKey($a.id)) { $inv.locaux[$a.id] = @() }
            $inv.locaux[$a.id] += [pscustomobject]@{ dossier = $d.Name; chemin = $d.FullName; nom = $a.nom; lien = $lien; protege = ($estLien -or (Test-Path -LiteralPath (Join-Path $d.FullName 'Source')) -or (Test-Path -LiteralPath (Join-Path $d.FullName '.git'))) }
        }
    }
    foreach ($b in $Bibs) {
        $w = Join-Path $b 'steamapps\workshop\content\294100'
        if (Test-Path -LiteralPath $w) {
            foreach ($d in [IO.Directory]::GetDirectories($w)) {
                $n = [IO.Path]::GetFileName($d); if ($inv.atelier.ContainsKey($n)) { continue }
                $a = Lire-About $d; if (-not $a) { continue }
                $inv.atelier[$n] = [pscustomobject]@{ id = $a.id; nom = $a.nom; chemin = $d; version = $a.version }
                if (-not $inv.parId.ContainsKey($a.id)) { $inv.parId[$a.id] = @() }; $inv.parId[$a.id] += $n
            }
        }
        $r = Lire-Registre $b; foreach ($c in $r.Keys) { $inv.registre[$c] = $r[$c] }
    }
    return $inv
}

# Version que Steam publie en ce moment pour chaque mod (service public de Steam, sans compte ; seuls les numéros des mods sont envoyés).
# $Fichier : réponse toute faite, pour les essais.
function Lire-Publies([string[]]$Numeros, [string]$Fichier) {
    $r = @{}
    if ($Fichier) { $j = [IO.File]::ReadAllText($Fichier) | ConvertFrom-Json; foreach ($p in $j.PSObject.Properties) { $r[$p.Name] = [string]$p.Value }; return $r }
    for ($i = 0; $i -lt $Numeros.Count; $i += 100) {
        $lot = @($Numeros[$i..([Math]::Min($i + 99, $Numeros.Count - 1))]); $corps = @{ itemcount = $lot.Count }
        for ($j = 0; $j -lt $lot.Count; $j++) { $corps["publishedfileids[$j]"] = $lot[$j] }
        try {
            $x = Invoke-RestMethod -Method Post -Uri 'https://api.steampowered.com/ISteamRemoteStorage/GetPublishedFileDetails/v1/' -Body $corps -TimeoutSec 30 -UseBasicParsing
            foreach ($d in $x.response.publishedfiledetails) { if ($d.hcontent_file) { $r[[string]$d.publishedfileid] = [string]$d.hcontent_file } }
        } catch { Dire "  Steam injoignable : dernières versions non vérifiées ($($_.Exception.Message))." DarkYellow; break }
    }
    return $r
}

# Remplace la liste de mods actifs de ModsConfig.xml en gardant le reste du fichier et son encodage.
function Ecrire-Liste([string]$Fichier, [string[]]$Ids) {
    $o = [IO.File]::ReadAllBytes($Fichier); $bom = $o.Length -ge 3 -and $o[0] -eq 0xEF -and $o[1] -eq 0xBB -and $o[2] -eq 0xBF
    $t = [IO.File]::ReadAllText($Fichier); $nl = if ($t.Contains("`r`n")) { "`r`n" } else { "`n" }
    $bloc = '<activeMods>' + $nl + (($Ids | ForEach-Object { "    <li>$_</li>" }) -join $nl) + $nl + '  </activeMods>'
    $m = New-Object Text.RegularExpressions.Regex('(?s)<activeMods\s*/>|<activeMods>.*?</activeMods>')
    if (-not $m.IsMatch($t)) { throw 'ModsConfig.xml ne contient pas de liste de mods.' }
    [IO.File]::WriteAllText($Fichier, $m.Replace($t, $bloc.Replace('$', '$$'), 1), (New-Object Text.UTF8Encoding($bom)))
}

function Lire-Sha([string]$Fichier) { return (Get-FileHash -LiteralPath $Fichier -Algorithm SHA256).Hash.ToLowerInvariant() }

# Fait retélécharger des mods par Steam, dans la version qu'il publie : Steam fermé, les mods sortent de son registre (copié avant) et leurs
# dossiers sont mis de côté ; Steam les reprend à son démarrage. Les anciens dossiers ne sont supprimés qu'une fois les nouveaux arrivés.
# NON PROUVÉ avec le vrai Steam (comme dans l'ancien outil) : essayé avec un faux Steam seulement.
function Retelecharger([string[]]$Numeros, [string[]]$Bibs, [string]$Sauvegarde, [string]$Steam, [int]$Attente) {
    if (-not $Steam) { $p = Get-ItemProperty -Path 'HKCU:\Software\Valve\Steam' -ErrorAction SilentlyContinue; if ($p -and $p.PSObject.Properties['SteamExe']) { $Steam = $p.SteamExe -replace '/', '\' } }
    if (-not $Steam -or -not (Test-Path -LiteralPath $Steam)) { Dire '  Steam introuvable.' Red; return $false }
    $ouvert = { [bool](Get-Process -Name steam -ErrorAction SilentlyContinue | Where-Object { -not $_.Path -or $_.Path -ieq $Steam }) }
    if ($Steam -like '*.exe' -and (& $ouvert)) {
        Dire '  Fermeture de Steam...'; Start-Process -FilePath $Steam -ArgumentList '-shutdown'
        for ($i = 0; $i -lt 120 -and (& $ouvert); $i++) { Start-Sleep -Seconds 1 }
        if (& $ouvert) { Dire '  Steam ne s''est pas fermé : ferme-le toi-même, puis relance.' Red; return $false }
    }
    $cote = New-Object Collections.Generic.List[string]; $k = 0
    foreach ($b in $Bibs) {
        $k++; $acf = Join-Path $b 'steamapps\workshop\appworkshop_294100.acf'; if (-not (Test-Path -LiteralPath $acf)) { continue }
        New-Item -ItemType Directory -Force -Path (Join-Path $Sauvegarde 'Steam') | Out-Null
        Copy-Item -LiteralPath $acf -Destination (Join-Path $Sauvegarde "Steam\$k-appworkshop_294100.acf")
        $t = [IO.File]::ReadAllText($acf)
        foreach ($n in $Numeros) {
            $t = [regex]::Replace($t, '[ \t]*"' + $n + '"\s*\{[^{}]*\}[ \t]*(\r?\n)?', '')
            $d = Join-Path $b "steamapps\workshop\content\294100\$n"
            if (Test-Path -LiteralPath $d) {
                $dest = Join-Path $b "steamapps\workshop\mods-du-groupe-anciens\$n"; if (Test-Path -LiteralPath $dest) { [IO.Directory]::Delete($dest, $true) }
                New-Item -ItemType Directory -Force -Path (Split-Path $dest) | Out-Null; [IO.Directory]::Move($d, $dest); $cote.Add($dest)
            }
        }
        [IO.File]::WriteAllText($acf, $t, (New-Object Text.UTF8Encoding $false))
    }
    Dire '  Steam redémarre et retélécharge ces mods (laisse cette fenêtre ouverte)...'
    if ($Steam -like '*.exe') { Start-Process -FilePath $Steam -ArgumentList '-silent' } else { Start-Process -FilePath $Steam -ArgumentList '-silent' -WindowStyle Hidden }
    $fin = (Get-Date).AddSeconds($Attente); $vu = -1
    while ($true) {
        $r = @{}; foreach ($b in $Bibs) { $x = Lire-Registre $b; foreach ($c in $x.Keys) { $r[$c] = $x[$c] } }
        $n = @($Numeros | Where-Object { $i = $_; $r.ContainsKey($i) -and @($Bibs | Where-Object { Test-Path -LiteralPath (Join-Path $_ "steamapps\workshop\content\294100\$i\About\About.xml") }).Count }).Count
        if ($n -ne $vu) { Dire "  Steam : $n mod(s) sur $($Numeros.Count)"; $vu = $n }
        if ($n -eq $Numeros.Count) { foreach ($d in $cote) { [IO.Directory]::Delete($d, $true) }; return $true }
        if ((Get-Date) -gt $fin) { Dire "  Steam n'a pas fini à temps. Les anciens dossiers sont gardés dans steamapps\workshop\mods-du-groupe-anciens." Yellow; return $false }
        Start-Sleep -Milliseconds 1000
    }
}
