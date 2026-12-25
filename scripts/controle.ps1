<#
Contrôle d'avant-partie : ce PC a-t-il le même jeu, les mêmes mods et les mêmes réglages que l'hôte ?

Hôte : « Creer la reference (hote).bat », ou   controle.ps1 -CreerReference [-ListeMods <ModsConfig.xml, liste RimSort ou texte>]
Ami  : « Controle avant partie.bat », avec reference.json dans le même dossier.

Ne modifie rien, n'envoie rien sur le réseau, n'installe rien. Seul -CreerReference écrit un fichier : reference.json.
Code de sortie : 0 vert, 1 rouge, 2 contrôle impossible (jamais vert dans le doute).
Repris de l'ancien outil du groupe : recherche de Steam et du jeu, lecture des About.xml, réglages personnels ignorés.
Tests : -Jeu, -Donnees, -Atelier remplacent les dossiers trouvés tout seuls.
Pour Installer.bat et PublierSession.bat, qui réutilisent ce script au lieu de le recopier :
  -Bibliotheque : charge seulement les fonctions ( . controle.ps1 -Bibliotheque ) ;
  -Remplacer @{ id = @{ chemin = ...; dossier = ... } } : lire ce mod à cet endroit, ses réglages sous le nom « dossier » ;
  -Sortie <fichier> : écrit aussi les écarts en JSON.
#>
param(
    [switch]$CreerReference,
    [string]$Reference = '',
    [string]$ListeMods = '',
    [string]$Jeu = '',
    [string]$Donnees = '',
    [string[]]$Atelier = @(),
    [switch]$Bibliotheque,
    [hashtable]$Remplacer = @{},
    [string]$Sortie = ''
)
$ErrorActionPreference = 'Stop'
$chrono = [Diagnostics.Stopwatch]::StartNew()
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch { }
if (-not $Reference) { $Reference = Join-Path $PSScriptRoot 'reference.json' }
if (-not $Donnees) { $Donnees = Join-Path $env:USERPROFILE 'AppData\LocalLow\Ludeon Studios\RimWorld by Ludeon Studios' }
$MULTI = 'rimworld.multiplayer'; $MAISON = 'raysor.multiplayerfixes'; $ANCIEN = 'rwmt.multiplayer'

# Réglages propres à chaque joueur (caméra, interface, affichage) : jamais comparés.
$REGLAGES_PERSONNELS = @($MULTI, $ANCIEN, 'dubwise.dubsmintmenus', 'dubwise.dubsmintminimap', 'arandomkiwi.rimthemes', 'brrainz.cameraplus',
    'giantspacehamster.moody', 'fluffy.modmanager', 'jelly.modswitch', 'jaxe.rimhud', 'telefonmast.graphicssettings',
    'derekbickley.ltocolonygroupsfinal', 'merthsoft.designatorshapes', 'mlie.usethisinstead', 'm00nl1ght.mappreview')
# Champs qui changent tout seuls ou qui sont privés : ni comparés, ni écrits dans la référence.
$CHAMPS_IGNORES = '(?i)(last(seen|version|used|opened|update|played)|windowpos|windowrect|windowsize|timestamp|password|passwd|token|secret|api_?key|webhook|auth|user_?name|pseudo|steam_?id|email|path$|folder$|directory)'

Add-Type -TypeDefinition @'
using System; using System.Collections.Generic; using System.IO; using System.Security.Cryptography; using System.Text;
public static class EmpreinteMod {
    static string Hexa(byte[] b, int n) { var s = new StringBuilder(); for (int i = 0; i < n; i++) s.Append(b[i].ToString("x2")); return s.ToString(); }
    public static string Texte(string t) { using (var h = SHA256.Create()) return Hexa(h.ComputeHash(Encoding.UTF8.GetBytes(t)), 8); }
    // Retourne { nb code, empreinte code, nb définitions, empreinte définitions } pour Assemblies, Defs et Patches des dossiers chargés.
    // Les fins de ligne des XML ne comptent pas : Git ou Steam peuvent les changer sans changer le mod.
    public static string[] Mod(string racine, string[] dossiers) {
        var vus = new HashSet<string>(StringComparer.OrdinalIgnoreCase); var code = new List<string>(); var defs = new List<string>();
        racine = Path.GetFullPath(racine).TrimEnd('\\');
        using (var h = SHA256.Create())
        foreach (var d in dossiers) foreach (var genre in new[] { "Assemblies", "Defs", "Patches" }) {
            var p = Path.Combine(racine, d.Replace('/', '\\').Trim('\\'), genre); if (!Directory.Exists(p)) continue;
            foreach (var f in Directory.GetFiles(p, "*", SearchOption.AllDirectories)) {
                var ext = Path.GetExtension(f).ToLowerInvariant(); if (ext != ".xml" && ext != ".dll") continue;
                var plein = Path.GetFullPath(f); if (!vus.Add(plein)) continue;
                var o = File.ReadAllBytes(plein); int n = o.Length;
                if (ext == ".xml") { n = 0; for (int i = 0; i < o.Length; i++) if (!(o[i] == 13 && i + 1 < o.Length && o[i + 1] == 10)) o[n++] = o[i]; }
                (ext == ".dll" ? code : defs).Add(plein.Substring(racine.Length).ToLowerInvariant() + ":" + Hexa(h.ComputeHash(o, 0, n), 16));
            }
        }
        code.Sort(StringComparer.Ordinal); defs.Sort(StringComparer.Ordinal);
        return new[] { code.Count.ToString(), Texte(string.Join("\n", code)), defs.Count.ToString(), Texte(string.Join("\n", defs)) };
    }
}
'@

function Dire([string]$Texte, [string]$Couleur = 'Gray') { Write-Host $Texte -ForegroundColor $Couleur }
function Impossible([string]$Texte) { Dire ''; Dire "CONTRÔLE IMPOSSIBLE : $Texte" Yellow; exit 2 }

function Trouver-Bibliotheques {
    $l = New-Object Collections.Generic.List[string]
    foreach ($cle in 'HKCU:\Software\Valve\Steam', 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam', 'HKLM:\SOFTWARE\Valve\Steam') {
        $p = Get-ItemProperty -Path $cle -ErrorAction SilentlyContinue; if (-not $p) { continue }
        $s = if ($p.PSObject.Properties['SteamPath']) { $p.SteamPath } elseif ($p.PSObject.Properties['InstallPath']) { $p.InstallPath } else { continue }
        $s = $s -replace '/', '\'; if (-not ($l -contains $s)) { $l.Add($s) }
        $vdf = Join-Path $s 'steamapps\libraryfolders.vdf'
        if (Test-Path -LiteralPath $vdf) { foreach ($m in [regex]::Matches([IO.File]::ReadAllText($vdf), '"path"\s+"([^"]+)"')) { $q = $m.Groups[1].Value -replace '\\\\', '\'; if (-not ($l -contains $q)) { $l.Add($q) } } }
    }
    return , $l.ToArray()
}

function Lire-About([string]$Dossier) {
    $f = Join-Path $Dossier 'About\About.xml'; if (-not (Test-Path -LiteralPath $f)) { return $null }
    $a = @{ id = ''; nom = ''; version = '' }
    try {
        $x = New-Object Xml.XmlDocument; $x.LoadXml([IO.File]::ReadAllText($f))
        foreach ($n in $x.DocumentElement.ChildNodes) { switch ($n.LocalName.ToLowerInvariant()) { 'packageid' { $a.id = $n.InnerText.Trim() } 'name' { $a.nom = $n.InnerText.Trim() } 'modversion' { $a.version = $n.InnerText.Trim() } } }
    } catch {   # RimWorld accepte des About.xml mal formés : lecture au mot
        $t = [regex]::Replace([IO.File]::ReadAllText($f), '(?s)<(modDependencies\w*|loadAfter\w*|loadBefore\w*|incompatibleWith\w*|forceLoad\w*)>.*?</\1>', '')
        foreach ($p in @(@('id', 'packageId'), @('nom', 'name'), @('version', 'modVersion'))) { $a[$p[0]] = [regex]::Match($t, "(?is)<$($p[1])\b[^>]*>\s*(.*?)\s*</").Groups[1].Value }
    }
    if (-not $a.id) { return $null }
    $a.id = $a.id.ToLowerInvariant(); if (-not $a.nom) { $a.nom = $a.id }
    return $a
}

# Dossiers du mod chargés par cette version du jeu. Les conditions « si tel mod est actif » sont toutes prises.
function Lire-Dossiers([string]$Racine, [version]$Version) {
    $lf = Join-Path $Racine 'LoadFolders.xml'
    if (Test-Path -LiteralPath $lf) {
        $x = New-Object Xml.XmlDocument; $x.LoadXml([IO.File]::ReadAllText($lf)); $choix = $null; $mieux = [version]'0.0'
        foreach ($n in $x.DocumentElement.ChildNodes) {
            if ($n.NodeType -ne 'Element') { continue }
            $v = $null; if ([version]::TryParse(($n.LocalName -replace '^v', ''), [ref]$v)) { if ($v -le $Version -and $v -gt $mieux) { $mieux = $v; $choix = $n } }
            elseif ($n.LocalName -ieq 'default' -and -not $choix) { $choix = $n }
        }
        if ($choix) { return , [string[]]@($choix.ChildNodes | Where-Object { $_.NodeType -eq 'Element' } | ForEach-Object { $_.InnerText.Trim().Trim('/', '\') } | Select-Object -Unique) }
    }
    $mieux = $null
    foreach ($d in [IO.Directory]::GetDirectories($Racine)) { $v = $null; if ([version]::TryParse([IO.Path]::GetFileName($d), [ref]$v) -and $v -le $Version -and (-not $mieux -or $v -gt $mieux)) { $mieux = $v } }
    $l = @('Common', ''); if ($mieux) { $l += "$mieux" }
    return , [string[]]$l
}

function Lire-Liste([string]$Fichier) {
    $t = [IO.File]::ReadAllText($Fichier); $b = [regex]::Match($t, '(?s)<activeMods>(.*?)</activeMods>')
    if ($b.Success) { return , [string[]]@([regex]::Matches($b.Groups[1].Value, '<li>\s*([^<]+?)\s*</li>') | ForEach-Object { $_.Groups[1].Value.ToLowerInvariant() }) }
    if ($t -match '<activeMods') { return , [string[]]@() }
    return , [string[]]@($t -split "\r?\n" | ForEach-Object { $_.Trim().ToLowerInvariant() } | Where-Object { $_ -and -not $_.StartsWith('#') })
}

# Réglages d'un mod : une empreinte par champ de premier niveau. Les valeurs elles-mêmes ne sortent jamais de ce PC.
function Lire-Champs($Champs, [string]$Prefixe, $Parent, [string]$Id) {
    foreach ($n in $Parent.ChildNodes) {
        if ($n.NodeType -ne 'Element' -or $n.LocalName -match $CHAMPS_IGNORES) { continue }
        $v = ($n.OuterXml -replace '\s+', ' ') -replace '> <', '><'
        if ($v -match '(?i)[a-z]:[\\/]|7656119\d{10}') { continue }
        $c = "$Prefixe$($n.LocalName)"; $Champs[$c] = [EmpreinteMod]::Texte("$Id|$c|$v")
    }
}
function Lire-Reglages([string]$Id, [string]$NomDossier) {
    $champs = @{}
    $dc = Join-Path $Donnees 'Config'; if (-not (Test-Path -LiteralPath $dc)) { return $champs }
    foreach ($f in [IO.Directory]::GetFiles($dc, 'Mod_*.xml')) {
        $n = [IO.Path]::GetFileNameWithoutExtension($f); $debut = "Mod_${NomDossier}_"; if (-not $n.StartsWith($debut, [StringComparison]::OrdinalIgnoreCase)) { continue }
        $x = New-Object Xml.XmlDocument
        try { $x.LoadXml([IO.File]::ReadAllText($f)) } catch { $champs[$n.Substring($debut.Length) + ' (fichier illisible)'] = 'illisible'; continue }
        foreach ($b in $x.DocumentElement.ChildNodes) { if ($b.NodeType -eq 'Element') { Lire-Champs $champs "$($n.Substring($debut.Length))/" $b $Id } }
    }
    return $champs
}

# Relevé complet de ce PC, dans la même forme que la référence.
function Relever([string[]]$Voulus) {
    $r = @{ mods = @{}; installes = @{}; dlcInstalles = @() }
    $r.jeu = [IO.File]::ReadAllText((Join-Path $Jeu 'Version.txt')).Trim()
    $version = [version][regex]::Match($r.jeu, '^\d+\.\d+').Value
    $fichier = if ($ListeMods) { $ListeMods } else { Join-Path $Donnees 'Config\ModsConfig.xml' }
    if (-not (Test-Path -LiteralPath $fichier)) { Impossible 'liste de mods introuvable. Lance le jeu une fois, puis recommence.' }
    $brut = Lire-Liste $fichier; if ($brut.Count -eq 0) { Impossible 'la liste de mods est vide ou illisible.' }
    $r.dlc = @($brut | Where-Object { $_ -like 'ludeon.rimworld.*' } | Sort-Object)
    foreach ($d in [IO.Directory]::GetDirectories((Join-Path $Jeu 'Data'))) { $a = Lire-About $d; if ($a -and $a.id -like 'ludeon.rimworld.*') { $r.dlcInstalles += $a.id } }
    $r.ordre = @($brut | Where-Object { $_ -notlike 'ludeon.rimworld*' } | ForEach-Object { $_ -replace '_steam$', '' })
    # Où est chaque mod : copie locale d'abord, sauf « _steam » qui désigne celle de l'Atelier.
    $local = @{}; $atel = @{}; $dates = @{}
    $dm = Join-Path $Jeu 'Mods'; if (Test-Path -LiteralPath $dm) { foreach ($d in [IO.Directory]::GetDirectories($dm)) { $a = Lire-About $d; if ($a -and -not $local.ContainsKey($a.id)) { $a.chemin = $d; $local[$a.id] = $a } } }
    foreach ($w in $Atelier) {
        if (-not (Test-Path -LiteralPath $w)) { continue }
        foreach ($d in [IO.Directory]::GetDirectories($w)) { $a = Lire-About $d; if ($a -and -not $atel.ContainsKey($a.id)) { $a.chemin = $d; $a.atelier = [IO.Path]::GetFileName($d); $atel[$a.id] = $a } }
        $acf = Join-Path (Split-Path (Split-Path $w)) 'appworkshop_294100.acf'
        if (Test-Path -LiteralPath $acf) {
            $bloc = [regex]::Match([IO.File]::ReadAllText($acf), '"WorkshopItemsInstalled"\s*\{((?:[^{}]|\{[^{}]*\})*)\}').Groups[1].Value
            foreach ($m in [regex]::Matches($bloc, '"(\d+)"\s*\{[^{}]*?"timeupdated"\s+"(\d+)"')) { $dates[$m.Groups[1].Value] = [long]$m.Groups[2].Value }
        }
    }
    foreach ($id in $Remplacer.Keys) {
        $a = Lire-About $Remplacer[$id].chemin; if (-not $a) { Impossible "mod $id illisible." }
        $a.chemin = $Remplacer[$id].chemin; $a.dossier = $Remplacer[$id].dossier
        if ($a.chemin -match '\\294100\\(\d+)\\?$') { $a.atelier = $Matches[1] }
        $local[$id] = $a
    }
    $steam = @{}; foreach ($m in $brut) { if ($m -like '*_steam') { $steam[($m -replace '_steam$', '')] = $true } }
    foreach ($id in @(@($r.ordre) + @($Voulus) | Where-Object { $_ } | Select-Object -Unique)) {
        $a = if ($steam.ContainsKey($id) -and $atel.ContainsKey($id)) { $atel[$id] } elseif ($local.ContainsKey($id)) { $local[$id] } elseif ($atel.ContainsKey($id)) { $atel[$id] } else { $null }
        if (-not $a) { continue }
        $e = [EmpreinteMod]::Mod($a.chemin, (Lire-Dossiers $a.chemin $version))
        $r.mods[$id] = [ordered]@{ id = $id; nom = $a.nom; version = $a.version; atelier = "$($a.atelier)"; maj = [long]$dates["$($a.atelier)"]; nbCode = [int]$e[0]; code = $e[1]; nbDefs = [int]$e[2]; defs = $e[3]
            reglages = $(if ($REGLAGES_PERSONNELS -contains $id) { @{} } else { Lire-Reglages $id $(if ($a.dossier) { $a.dossier } else { [IO.Path]::GetFileName($a.chemin) }) }) }
    }
    $r.hugslib = @{}; $hl = Join-Path $Donnees 'HugsLib\ModSettings.xml'
    if ($r.ordre -contains 'unlimitedhugs.hugslib' -and (Test-Path -LiteralPath $hl)) {
        $x = New-Object Xml.XmlDocument; $x.LoadXml([IO.File]::ReadAllText($hl))
        foreach ($b in $x.DocumentElement.ChildNodes) { if ($b.NodeType -eq 'Element') { Lire-Champs $r.hugslib "$($b.LocalName)/" $b 'hugslib' } }
    }
    return $r
}

if ($Bibliotheque) { return }

# ---- Dossiers de ce PC ----
if (-not $Jeu -or $Atelier.Count -eq 0) {
    $bibs = Trouver-Bibliotheques
    if (-not $Jeu) { foreach ($b in $bibs) { $p = Join-Path $b 'steamapps\common\RimWorld'; if (Test-Path -LiteralPath (Join-Path $p 'Version.txt')) { $Jeu = $p; break } } }
    if ($Atelier.Count -eq 0) { $Atelier = @($bibs | ForEach-Object { Join-Path $_ 'steamapps\workshop\content\294100' }) }
}
if (-not $Jeu -or -not (Test-Path -LiteralPath (Join-Path $Jeu 'Version.txt'))) { Impossible 'RimWorld est introuvable sur ce PC.' }

# ---- Hôte : écrire la référence ----
if ($CreerReference) {
    try {
        $r = Relever @(); $manque = @($r.ordre | Where-Object { -not $r.mods.ContainsKey($_) })
        if ($manque.Count) { Impossible "mods de la liste introuvables sur ce PC : $($manque -join ', ')" }
        if ($r.ordre -notcontains $MULTI) { Impossible "« RimWorld Multiplayer » n'est pas dans la liste de mods contrôlée." }
        if ($r.ordre -contains $ANCIEN) { Impossible "l'ancien multijoueur ($ANCIEN) est encore dans la liste : retire-le." }
        $j = [ordered]@{ format = 1; date = (Get-Date -Format 'yyyy-MM-dd HH:mm'); jeu = $r.jeu; dlc = $r.dlc; mods = @($r.ordre | ForEach-Object { $r.mods[$_] }); hugslib = $r.hugslib }
        $t = ConvertTo-Json -InputObject $j -Depth 6 -Compress
        if ($t -match '(?i)[a-z]:\\\\|7656119\d{10}') { Impossible 'un chemin ou un identifiant Steam serait écrit dans la référence. Rien n''a été écrit.' }
        [IO.File]::WriteAllText($Reference, $t, (New-Object Text.UTF8Encoding $false))
    } catch { Impossible $_.Exception.Message }
    Dire "Référence écrite : $Reference" Green
    Dire "Jeu $($r.jeu), $($r.dlc.Count) DLC, $($r.ordre.Count) mods, RimWorld Multiplayer $($r.mods[$MULTI].version), en $([Math]::Round($chrono.Elapsed.TotalSeconds, 1)) s."
    if ($r.mods.ContainsKey($MAISON)) { Dire "Raysor's Multiplayer Fixes $($r.mods[$MAISON].version)." } else { Dire "Attention : Raysor's Multiplayer Fixes n'est pas dans cette liste." Yellow }
    exit 0
}

# ---- Ami : comparer ----
if (-not (Test-Path -LiteralPath $Reference)) { Impossible 'le fichier reference.json (donné par l''hôte) doit être dans le même dossier que ce contrôle.' }
$h = $null; try { $h = [IO.File]::ReadAllText($Reference) | ConvertFrom-Json } catch { }
if (-not $h -or $h.format -ne 1 -or -not $h.jeu -or @($h.mods).Count -eq 0) { Impossible 'reference.json est abîmé ou vient d''une autre version du contrôle. Redemande-le à l''hôte.' }
try {
    $r = Relever @($h.mods | ForEach-Object { $_.id })
} catch { Impossible $_.Exception.Message }
$ecarts = New-Object Collections.Generic.List[object]
function Ecart([string]$Groupe, [string]$Texte, [string]$Id = '') { $ecarts.Add([pscustomobject]@{ groupe = $Groupe; texte = $Texte; id = $Id }) }
function Nom-Dlc([string]$Id) { (Get-Culture).TextInfo.ToTitleCase(($Id -replace '^ludeon\.rimworld\.', '')) }
function Jour([long]$t) { ([DateTimeOffset]::FromUnixTimeSeconds($t)).LocalDateTime.ToString('dd/MM/yyyy') }

if ($r.jeu -ne $h.jeu) { Ecart 'Jeu' "RimWorld : version $($r.jeu) chez toi, $($h.jeu) chez l'hôte" }
foreach ($d in @($h.dlc)) { if ($r.dlc -notcontains $d -or $r.dlcInstalles -notcontains $d) { Ecart 'DLC' $(if ($r.dlcInstalles -contains $d) { "$(Nom-Dlc $d) : installé mais désactivé chez toi, actif chez l'hôte" } else { "$(Nom-Dlc $d) : absent chez toi, actif chez l'hôte" }) } }
foreach ($d in $r.dlc) { if (@($h.dlc) -notcontains $d) { Ecart 'DLC' "$(Nom-Dlc $d) : actif chez toi, pas chez l'hôte" } }
$idsHote = @($h.mods | ForEach-Object { $_.id })
foreach ($m in $h.mods) {
    $n = $m.nom
    if (-not $r.mods.ContainsKey($m.id)) { Ecart 'Mods absents' "mod $n : absent chez toi$(if ($m.atelier) { " (Atelier Steam n° $($m.atelier))" } else { ' (à demander à l''hôte)' })" $m.id; continue }
    $a = $r.mods[$m.id]
    if ($r.ordre -notcontains $m.id) { Ecart 'Mods absents' "mod $n : installé mais pas activé chez toi" $m.id }
    if ($a.version -ne $m.version) { Ecart 'Versions' "mod $n : version $(if ($a.version) { $a.version } else { 'non indiquée' }) chez toi, $(if ($m.version) { $m.version } else { 'non indiquée' }) chez l'hôte" $m.id }
    elseif ($a.code -ne $m.code -or $a.defs -ne $m.defs) {
        $quoi = @(); if ($a.code -ne $m.code) { $quoi += 'code' }; if ($a.defs -ne $m.defs) { $quoi += 'définitions' }
        $date = if ($a.maj -and $m.maj -and $a.maj -ne $m.maj) { ", mis à jour le $(Jour $a.maj) chez toi, le $(Jour $m.maj) chez l'hôte" } else { '' }
        Ecart 'Versions' "mod $n : fichiers différents de ceux de l'hôte ($($quoi -join ' et '))$date" $m.id
    }
}
foreach ($id in $r.ordre) { if ($idsHote -notcontains $id) { Ecart 'Mods en trop' "mod $(if ($r.mods.ContainsKey($id)) { $r.mods[$id].nom } else { $id }) : activé chez toi, pas chez l'hôte" } }
# Ordre : sur les mods communs seulement, pour ne pas répéter un mod absent.
$mien = @($r.ordre | Where-Object { $idsHote -contains $_ }); $sien = @($idsHote | Where-Object { $mien -contains $_ })
for ($i = 0; $i -lt [Math]::Min($mien.Count, $sien.Count); $i++) {
    if ($mien[$i] -ne $sien[$i]) { Ecart 'Ordre' "ordre des mods différent à partir du rang $($i + 1) : $($r.mods[$mien[$i]].nom) chez toi, $(($h.mods | Where-Object { $_.id -eq $sien[$i] }).nom) chez l'hôte"; break }
}
function Comparer-Reglages([string]$Nom, $Moi, $Hote) {
    $x = @{}; if ($Hote) { foreach ($p in $Hote.PSObject.Properties) { $x[$p.Name] = $p.Value } }
    $d = @(@($Moi.Keys) + @($x.Keys) | Select-Object -Unique | Where-Object { $Moi[$_] -ne $x[$_] } | Sort-Object)
    if ($d.Count) { Ecart 'Réglages' "réglages de $Nom différents : $(($d | Select-Object -First 4 | ForEach-Object { ($_ -split '/')[-1] }) -join ', ')$(if ($d.Count -gt 4) { " et $($d.Count - 4) autre(s)" })" }
}
foreach ($m in $h.mods) { if ($r.mods.ContainsKey($m.id) -and $r.ordre -contains $m.id) { Comparer-Reglages $m.nom $r.mods[$m.id].reglages $m.reglages } }
Comparer-Reglages 'HugsLib' $r.hugslib $h.hugslib
if ($Sortie) { [IO.File]::WriteAllText($Sortie, (ConvertTo-Json -InputObject @{ ecarts = $ecarts.ToArray() } -Depth 3), (New-Object Text.UTF8Encoding $false)) }

Dire "Contrôle d'avant-partie : $(@($h.mods).Count) mods comparés à la référence de l'hôte du $($h.date)."
if ($ecarts.Count -eq 0) {
    Dire ''; Dire '  VERT : tout est identique à l''hôte. Tu peux rejoindre la partie.' Green
    Dire "  ($([Math]::Round($chrono.Elapsed.TotalSeconds, 1)) s)"; exit 0
}
Dire ''; Dire "  ROUGE : $($ecarts.Count) écart(s) avec l'hôte." Red
$actifs = @($idsHote | Where-Object { $r.ordre -contains $_ }).Count
if ($actifs -lt 0.7 * $idsHote.Count) { Dire "  Ta liste active n'a que $actifs des $($idsHote.Count) mods de la partie : charge d'abord la liste de l'hôte, puis relance ce contrôle." Yellow }
$conseils = @{ 'Jeu' = 'Mets RimWorld à jour dans Steam.'; 'DLC' = 'Active les mêmes DLC que l''hôte dans la liste de mods.'; 'Mods absents' = 'Abonne-toi dans l''Atelier Steam, ou active le mod.'
    'Mods en trop' = 'Désactive ces mods.'; 'Versions' = 'Laisse Steam finir ses mises à jour ; si l''écart reste, l''hôte n''est peut-être pas à jour.'; 'Ordre' = 'Recharge la liste de mods donnée par l''hôte.'
    'Réglages' = 'Remets ces réglages comme chez l''hôte (options du mod).' }
foreach ($g in 'Jeu', 'DLC', 'Mods absents', 'Mods en trop', 'Versions', 'Ordre', 'Réglages') {
    $l = @($ecarts | Where-Object { $_.groupe -eq $g }); if (-not $l.Count) { continue }
    Dire ''; Dire "  $g ($($l.Count))" Yellow; foreach ($e in ($l | Select-Object -First 40)) { Dire "   - $($e.texte)" White }
    if ($l.Count -gt 40) { Dire "   ... et $($l.Count - 40) autres" White }
    Dire "     À faire : $($conseils[$g])"
}
Dire ''; Dire "  ($([Math]::Round($chrono.Elapsed.TotalSeconds, 1)) s ; rien n'a été modifié ni envoyé)"
exit 1
