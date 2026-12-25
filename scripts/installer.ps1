<#
Côté ami (Installer.bat), RimWorld fermé, avant chaque session : rend ce PC identique à la session de Raysor.
  1. mods hors Workshop du paquet : installés ou mis à jour dans Mods (ces dossiers-là seulement) ;
  2. mods du Workshop : comparés à la version de Raysor ; ce qui manque ou diffère est dit, Steam peut les reprendre après accord ;
  3. liste de mods : celle de Raysor, dans le même ordre ;
  4. réglages de mods : ceux du paquet (les réglages personnels, caméra ou interface, restent à l'ami) ;
  5. verdict par controle.ps1, le contrôle d'avant-partie : « Prêt » seulement si tout est identique.
Chaque fichier remplacé est d'abord copié : réglages dans « Sauvegardes session » (dossier de données du jeu), mods dans « Anciens mods du
groupe » (dossier du jeu). Ne touche jamais aux parties sauvegardées. N'envoie rien.
Code de sortie : 0 Prêt, 1 reste à régler, 2 impossible (rien n'a été modifié).

-Source : dossier du paquet (par défaut celui de ce script), archive .zip, ou adresse https.
Essais : -Jeu, -Donnees, -Bibliotheques, -SansSteam (ni question ni action sur Steam), -Steam (faux Steam), -Publies, -SansFenetre.
#>
param(
    [string]$Source = '', [string]$Jeu = '', [string]$Donnees = '', [string[]]$Bibliotheques = @(),
    [switch]$SansSteam, [string]$Steam = '', [int]$AttenteSteam = 1200, [string]$Publies = '', [switch]$SansFenetre
)
$ErrorActionPreference = 'Stop'
try { [Console]::OutputEncoding = New-Object Text.UTF8Encoding $false } catch { }
[Net.ServicePointManager]::SecurityProtocol = [Net.ServicePointManager]::SecurityProtocol -bor 3072
Add-Type -AssemblyName System.IO.Compression.FileSystem
$tempo = Join-Path ([IO.Path]::GetTempPath()) "mods-du-groupe-$PID"; $tempoJeu = ''; $modifie = $false
function Dire([string]$Texte, [string]$Couleur = 'Gray') { Write-Host $Texte -ForegroundColor $Couleur }
function Nettoyer { foreach ($d in $tempo, $tempoJeu) { if ($d -and (Test-Path -LiteralPath $d)) { try { [IO.Directory]::Delete($d, $true) } catch { } } } }
function Arreter([string]$Texte) { Nettoyer; Dire ''; Dire "IMPOSSIBLE : $Texte" Red; if ($modifie) { Dire 'L''installation s''est arrêtée en route. Relance Installer.bat.' Yellow } else { Dire 'Rien n''a été modifié.' Yellow }; exit 2 }
trap { Arreter "erreur inattendue ($($_.Exception.Message), ligne $($_.InvocationInfo.ScriptLineNumber)). Envoie une photo de cette fenêtre à Raysor." }

Dire ''; Dire '=== Mods du groupe : RimWorld multijoueur ===' Cyan

# ---- Paquet : tout est vérifié avant de toucher à quoi que ce soit ----
if (-not $Source) { $Source = $PSScriptRoot }
$enLigne = $Source -match '^https?://'
if ($enLigne -and $Source -notmatch '^https://|^http://127\.0\.0\.1[:/]') { Arreter 'l''adresse du paquet doit commencer par https.' }
New-Item -ItemType Directory -Force -Path $tempo | Out-Null
$abime = 'Demande à Raysor de te renvoyer le paquet (ou extrais-le de nouveau du .zip).'
function Prendre([string]$Nom) {   # chemin local et vérifié d'un fichier du paquet
    $f = Join-Path $dossierPaquet $Nom; $v = $man.fichiers.PSObject.Properties[$Nom]
    if (-not $v) { Arreter "le paquet est incomplet ($Nom absent du manifeste). $abime" }
    if ($enLigne -and -not (Test-Path -LiteralPath $f)) { Telecharger $Nom }
    if (-not (Test-Path -LiteralPath $f)) { Arreter "le paquet est incomplet : il manque $Nom. $abime" }
    if ((Get-Item -LiteralPath $f).Length -ne $v.Value.octets -or (Get-FileHash -LiteralPath $f -Algorithm SHA256).Hash -ne $v.Value.sha256) { Arreter "le paquet est abîmé : $Nom n'est pas celui de Raysor. $abime" }
    return $f
}
function Telecharger([string]$Nom) {
    # Sur GitHub, la dernière release porte la session ; les mods, plus gros, restent dans la release « mods » et ne sont pris que s'ils ont changé.
    $base = $Source.TrimEnd('/'); if ($Nom -like 'mod-*.zip') { $base = $base -replace '/releases/latest/download$', '/releases/download/mods' }
    $w = New-Object Net.WebClient; $w.Headers['User-Agent'] = 'mods-du-groupe'
    try { $w.DownloadFile("$base/$Nom", (Join-Path $dossierPaquet $Nom)) }
    catch {
        if ("$($_.Exception.GetBaseException().Message) $($_.Exception.InnerException.Message)" -match '404') { Arreter "$Nom n'est pas en ligne : Raysor n'a pas encore publié de session, ou il est en train de le faire. Réessaie dans cinq minutes." }
        Arreter "téléchargement impossible ($Nom). Vérifie ta connexion internet, puis relance."
    } finally { $w.Dispose() }
}
if ($enLigne) { $dossierPaquet = Join-Path $tempo 'paquet'; New-Item -ItemType Directory -Path $dossierPaquet | Out-Null; Telecharger 'manifeste.json' }
elseif ($Source -like '*.zip') {
    if (-not (Test-Path -LiteralPath $Source)) { Arreter "archive introuvable : $Source" }
    $dossierPaquet = Join-Path $tempo 'paquet'; try { [IO.Compression.ZipFile]::ExtractToDirectory($Source, $dossierPaquet) } catch { Arreter "l'archive est abîmée. $abime" }
} else { $dossierPaquet = $Source }
$man = $null; $fm = Join-Path $dossierPaquet 'manifeste.json'
if (-not (Test-Path -LiteralPath $fm)) { Arreter "le paquet est incomplet : il manque manifeste.json. $abime" }
try { $man = [IO.File]::ReadAllText($fm) | ConvertFrom-Json } catch { }
if (-not $man -or $man.format -ne 1 -or -not $man.fichiers -or @($man.mods).Count -eq 0) { Arreter "le paquet est abîmé : manifeste.json est illisible. $abime" }
$controle = Prendre 'controle.ps1'; $outils = Prendre 'outils.ps1'; $reference = Prendre 'reference.json'; $zipReglages = Prendre 'reglages.zip'
$refVoulue = $reference
. $controle -Bibliotheque -Jeu $Jeu -Donnees $Donnees
. $outils
$paquetMods = @($man.mods | Where-Object { $_.source -eq 'paquet' })
foreach ($m in $man.mods) {   # rien du manifeste ne sert de chemin sans être contrôlé
    if ($m.id -notmatch '^[a-z0-9][a-z0-9._-]*$' -or ($m.source -ne 'jeu' -and ($m.dossier -match '[\\/:*?"<>|]|^\.|\.$' -or -not $m.dossier)) -or ($m.source -eq 'atelier' -and $m.atelier -notmatch '^\d+$') -or ($m.source -eq 'paquet' -and $m.archive -notmatch '^mod-[A-Za-z0-9._-]+\.zip$')) { Arreter "le paquet est abîmé : mod « $($m.id) » mal décrit. $abime" }
}

# ---- Ce PC ----
if ($Bibliotheques.Count -eq 0) { $Bibliotheques = Trouver-Bibliotheques }
if ($Jeu -and -not (Test-DossierJeu $Jeu)) { Arreter "RimWorld est introuvable dans $Jeu." }
if (-not $Jeu) { $Jeu = Trouver-Jeu $Bibliotheques }
if (-not $Jeu -and -not $SansFenetre) {
    Dire 'RimWorld introuvable automatiquement : choisis son dossier dans la fenêtre qui s''ouvre.' Yellow
    Add-Type -AssemblyName System.Windows.Forms; $fen = New-Object Windows.Forms.FolderBrowserDialog; $fen.Description = 'Dossier de RimWorld (celui qui contient le dossier Data)'
    if ($fen.ShowDialog() -eq 'OK' -and (Test-DossierJeu $fen.SelectedPath)) { $Jeu = $fen.SelectedPath }
}
if (-not $Jeu) { Arreter 'RimWorld est introuvable sur ce PC. Vérifie qu''il est installé dans Steam.' }
$Jeu = $Jeu.TrimEnd('\'); $Donnees = $Donnees.TrimEnd('\')
Dire "Session du $($man.date) : $(@($man.mods).Count) mods, RimWorld Multiplayer $($man.multijoueur)."; Dire "RimWorld : $Jeu"
if (Test-JeuOuvert $Jeu) { Arreter 'RimWorld est ouvert. Ferme-le, puis relance Installer.bat.' }
$config = Join-Path $Donnees 'Config'; $fichierListe = Join-Path $config 'ModsConfig.xml'
if (-not (Test-Path -LiteralPath $fichierListe)) { Arreter 'pas encore de liste de mods sur ce PC. Lance RimWorld une fois, ferme-le, puis relance Installer.bat.' }
if ([IO.File]::ReadAllText($fichierListe) -notmatch '<activeMods') { Arreter 'le fichier ModsConfig.xml de ton jeu est illisible. Lance RimWorld une fois, ferme-le, puis relance.' }
$quand = Get-Date -Format 'yyyy-MM-dd_HH-mm-ss'; $sauvegarde = Join-Path $Donnees "Sauvegardes session\$quand"
$problemes = New-Object Collections.Generic.List[string]

# Quels mods du paquet faut-il poser ?
$modsJeu = Join-Path $Jeu 'Mods'; $fichierEtat = Join-Path $modsJeu '.mods-du-groupe.json'; $etat = @{}
if (Test-Path -LiteralPath $fichierEtat) { try { $j = [IO.File]::ReadAllText($fichierEtat) | ConvertFrom-Json; foreach ($p in $j.PSObject.Properties) { $etat[$p.Name] = [string]$p.Value } } catch { } }
$aPoser = @(); $lignes = @(); function Titre($m) { "$($m.nom) $($m.version)".Trim() }
foreach ($m in $paquetMods) {
    $cible = Join-Path $modsJeu $m.dossier; $la = Get-Item -LiteralPath $cible -Force -ErrorAction SilentlyContinue
    if ($la) {
        if (($la.Attributes -band [IO.FileAttributes]::ReparsePoint) -or (Test-Path -LiteralPath (Join-Path $cible 'Source')) -or (Test-Path -LiteralPath (Join-Path $cible '.git'))) { $lignes += "  $($m.nom) : dossier de développement, laissé tel quel."; continue }
        $e = [PaquetMod]::Empreinte($cible, $false, $false)
        if ($e[2] -eq $m.rapide -and ($etat[$m.dossier] -eq $m.empreinte -or [PaquetMod]::Empreinte($cible, $false, $true)[3] -eq $m.empreinte)) { $etat[$m.dossier] = $m.empreinte; $lignes += "  $(Titre $m) : déjà à jour."; continue }
    }
    $aPoser += $m
}
$zips = @{}; foreach ($m in $aPoser) {
    if ($enLigne) { Dire "  $($m.nom) : téléchargement ($([Math]::Round($man.fichiers.($m.archive).octets / 1MB, 1)) Mo)..." }
    $zips[$m.id] = Prendre $m.archive; $faux = [PaquetMod]::Verifier($zips[$m.id], $m.dossier); if ($faux) { Arreter "le paquet est abîmé : entrée inattendue dans $($m.archive). $abime" }
}
if (-not $enLigne) { foreach ($m in $paquetMods) { [void](Prendre $m.archive) } }   # paquet donné à la main : tout doit être là
if ($aPoser.Count) {
    $besoin = 2 * ($aPoser | Measure-Object -Property octets -Sum).Sum + 200MB; $libre = (New-Object IO.DriveInfo ([IO.Path]::GetPathRoot($Jeu))).AvailableFreeSpace
    if ($libre -lt $besoin) { Arreter "pas assez de place sur le disque du jeu : il faut $([Math]::Round($besoin / 1MB)) Mo libres." }
}

# Préparés à côté de Mods (même disque), vérifiés, puis échangés d'un coup.
Dire ''; Dire 'Mods du groupe :'; foreach ($l in $lignes) { Dire $l }
$tempoJeu = Join-Path $Jeu '.mods-du-groupe-temp'; $anciens = Join-Path $Jeu 'Anciens mods du groupe'
if (Test-Path -LiteralPath $tempoJeu) { [IO.Directory]::Delete($tempoJeu, $true) }
try {
    if ($aPoser.Count) { [void][IO.Directory]::CreateDirectory($tempoJeu) }
    foreach ($m in $aPoser) {
        if ($m.fichiers -gt 1000) { Dire "  $(Titre $m) : $($m.fichiers) fichiers à poser, une minute environ..." }
        [PaquetMod]::Extraire($zips[$m.id], $tempoJeu)
        if ([PaquetMod]::Empreinte((Join-Path $tempoJeu $m.dossier), $false, $false)[2] -ne $m.rapide) { Arreter "$($m.nom) n'a pas été extrait correctement. Relance ; si cela recommence, ton antivirus bloque peut-être un fichier." }
    }
} catch { if ($_.Exception.GetBaseException() -isnot [UnauthorizedAccessException]) { throw }; Arreter 'Windows refuse d''écrire dans le dossier de RimWorld. Fais un clic droit sur Installer.bat, puis « Exécuter en tant qu''administrateur ».' }
foreach ($m in $aPoser) {
    $cible = Join-Path $modsJeu $m.dossier; $ancien = Join-Path $anciens "$quand\$($m.dossier)"; $avant = Test-Path -LiteralPath $cible
    New-Item -ItemType Directory -Force -Path $modsJeu | Out-Null
    if ($avant) { New-Item -ItemType Directory -Force -Path (Split-Path $ancien) | Out-Null; [IO.Directory]::Move($cible, $ancien) }
    $modifie = $true
    try { [IO.Directory]::Move((Join-Path $tempoJeu $m.dossier), $cible) } catch { if ($avant) { [IO.Directory]::Move($ancien, $cible) }; throw }
    $etat[$m.dossier] = $m.empreinte; Dire "  $(Titre $m) : $(if ($avant) { 'mis à jour' } else { 'installé' })." Green
}
$texteEtat = ConvertTo-Json -InputObject $etat
if ($paquetMods.Count -and (-not (Test-Path -LiteralPath $fichierEtat) -or [IO.File]::ReadAllText($fichierEtat) -ne $texteEtat)) { New-Item -ItemType Directory -Force -Path $modsJeu | Out-Null; [IO.File]::WriteAllText($fichierEtat, $texteEtat, (New-Object Text.UTF8Encoding $false)) }
if (Test-Path -LiteralPath $anciens) { foreach ($d in @(Get-ChildItem -LiteralPath $anciens -Directory | Where-Object { $_.Name -match '^\d{4}-\d\d-\d\d_\d\d-\d\d-\d\d$' } | Sort-Object Name -Descending | Select-Object -Skip 3)) { [IO.Directory]::Delete($d.FullName, $true) } }

# ---- Mods du Workshop : présents, dans la version de Raysor, une seule copie ----
function Lien($m) { "https://steamcommunity.com/sharedfiles/filedetails/?id=$($m.atelier)" }
function Oui([string]$Question) { return (-not $SansSteam) -and (Read-Host "$Question [O/n]") -notmatch '^\s*n' }
function Lister($Mods) { foreach ($m in @($Mods | Select-Object -First 20)) { Dire "  - $($m.nom) : $(Lien $m)" Yellow }; if (@($Mods).Count -gt 20) { Dire "  ... et $(@($Mods).Count - 20) autres." Yellow } }
function Ouvrir-Pages($Mods) { foreach ($m in $Mods) { Start-Process "steam://url/CommunityFilePage/$($m.atelier)"; Read-Host "  $($m.nom) : clique sur « S'abonner » dans Steam, puis appuie sur Entrée" | Out-Null } }
$inv = Faire-Inventaire $Jeu $Bibliotheques
$voulus = New-Object Collections.Generic.List[string]; $dossiers = @{}; $manquants = @(); $copies = @(); $autres = @(); $dejaDit = @{}
foreach ($m in $man.mods) {
    $id = $m.id; $loc = @($inv.locaux[$id] | Where-Object { $_ })
    if ($m.source -eq 'atelier') {
        if (-not $inv.atelier.ContainsKey($m.atelier)) {
            $voulus.Add($id); $dejaDit[$id] = $true
            if ($loc.Count) { $dossiers[$id] = $loc[0].dossier; $copies += $m } else { $manquants += $m }
            continue
        }
        # Une copie dans Mods prendrait la place de celle de Steam : « _steam » désigne celle de Steam.
        if ($loc.Count) { $voulus.Add("${id}_steam"); Dire "  $($m.nom) : une copie traîne dans Mods\$($loc[0].dossier) ; la version Steam est activée à sa place." DarkYellow } else { $voulus.Add($id) }
        $dossiers[$id] = $m.atelier
        $jumeaux = @($inv.parId[$id] | Where-Object { $_ -ne $m.atelier })
        if ($jumeaux.Count) { $dejaDit[$id] = $true; $problemes.Add("$($m.nom) : en double. Tu es aussi abonné à un autre mod qui a le même identifiant ($($jumeaux -join ', ')) ; RimWorld n'en charge qu'un. Désabonne-toi de celui-là dans Steam (Raysor utilise $($m.atelier)).") }
        if ($inv.registre[$m.atelier] -ne $m.manifest) { $autres += $m }
    } elseif ($m.source -eq 'paquet') {
        $voulus.Add($id); $dossiers[$id] = $m.dossier
        $trop = @($loc | Where-Object { $_.dossier -ne $m.dossier })
        if ($trop.Count) { $dejaDit[$id] = $true; $problemes.Add("$($m.nom) : en double dans ton dossier Mods. Supprime $(($trop | ForEach-Object { "« $($_.dossier) »" }) -join ', '), garde « $($m.dossier) ».") }
    } else { $voulus.Add($id) }
}
if ($manquants.Count) {
    Dire ''; Dire "$($manquants.Count) mod(s) du Workshop ne sont pas installés chez toi :" Yellow; Lister $manquants
    if ($manquants.Count -gt 5) { $problemes.Add("$($manquants.Count) mods du Workshop manquent. Ouvre RimSort (sans lancer RimWorld) : il propose de les télécharger avec Steam (« Download with Steam client »). Attends que Steam ait fini.") }
    else { $problemes.Add("Mod(s) du Workshop manquant(s) : $(($manquants | ForEach-Object { $_.nom }) -join ', '). Abonne-toi sur Steam et attends la fin du téléchargement."); if (Oui 'Ouvrir leurs pages dans Steam pour t''y abonner ?') { Ouvrir-Pages $manquants } }
}
if ($copies.Count) {
    Dire ''; Dire "$($copies.Count) mod(s) du Workshop sont chez toi en copie dans Mods, sans abonnement Steam ; Steam ne les met jamais à jour :" Yellow; Lister $copies
    $problemes.Add("Abonne-toi sur Steam à : $(($copies | ForEach-Object { $_.nom }) -join ', '). Au prochain passage, la version Steam remplacera ta copie.")
    if (Oui 'Ouvrir leurs pages dans Steam, une par une ?') { Ouvrir-Pages $copies }
}
if ($autres.Count) {
    # Plus ancien ici : Steam donnera la version de Raysor. Plus récent ici (c'est celle que Steam publie) : Raysor est en retard.
    $pub = @{}; if ($Publies -or -not $SansSteam) { $pub = Lire-Publies @($autres | ForEach-Object { $_.atelier }) $Publies }
    $avance = @($autres | Where-Object { $pub[$_.atelier] -and $pub[$_.atelier] -eq $inv.registre[$_.atelier] }); $retard = @($autres | Where-Object { $avance -notcontains $_ })
    foreach ($m in $autres) { $dejaDit[$m.id] = $true }
    if ($retard.Count) {
        Dire ''; Dire "$($retard.Count) mod(s) du Workshop ne sont pas dans la version de Raysor :" Yellow; Lister $retard
        if (Oui 'Les faire retélécharger par Steam maintenant (Steam va redémarrer) ?') {
            [void](Retelecharger @($retard | ForEach-Object { $_.atelier }) $Bibliotheques $sauvegarde $Steam $AttenteSteam); $inv = Faire-Inventaire $Jeu $Bibliotheques
            $reste = @()
            foreach ($m in $retard) {
                if (-not $inv.atelier.ContainsKey($m.atelier) -or -not $inv.registre[$m.atelier]) { $problemes.Add("$($m.nom) : Steam ne l'a pas encore repris. Attends la fin de ses téléchargements.") }
                elseif ($inv.registre[$m.atelier] -ne $m.manifest) { $reste += $m } else { $dejaDit.Remove($m.id) }
            }
            $avance += $reste
        } else { $problemes.Add("Mod(s) dans une autre version que chez Raysor : $(($retard | ForEach-Object { $_.nom }) -join ', '). Laisse Steam finir ses mises à jour ; si rien ne bouge, désabonne-toi puis réabonne-toi à ces mods.") }
    }
    if ($avance.Count) { $problemes.Add("Raysor doit mettre à jour, puis republier la session : $(($avance | ForEach-Object { $_.nom }) -join ', '). Tu n'as rien à faire.") }
}

# ---- Liste de mods et réglages ----
function Sauver([string]$Fichier) {
    if (-not (Test-Path -LiteralPath $Fichier)) { return }
    $d = Join-Path $sauvegarde $Fichier.Substring($Donnees.Length + 1); New-Item -ItemType Directory -Force -Path (Split-Path $d) | Out-Null; Copy-Item -LiteralPath $Fichier -Destination $d
}
Dire ''; $actuels = Lire-Liste $fichierListe
if (($actuels -join '|') -ne ($voulus -join '|')) {
    Sauver $fichierListe; $modifie = $true; Ecrire-Liste $fichierListe $voulus.ToArray()
    Dire "Liste de mods : alignée sur celle de Raysor ($(@($voulus | Where-Object { $actuels -notcontains $_ }).Count) ajouté(s), $(@($actuels | Where-Object { $voulus -notcontains $_ }).Count) retiré(s), même ordre)." Green
} else { Dire 'Liste de mods : déjà identique.' }

$dr = Join-Path $tempo 'reglages'; [IO.Compression.ZipFile]::ExtractToDirectory($zipReglages, $dr); $changes = New-Object Collections.Generic.List[string]; $nb = 0
foreach ($m in $man.mods) {
    if ($m.source -eq 'jeu' -or $m.personnel -or -not $dossiers.ContainsKey($m.id)) { continue }
    $sien = "Mod_$($m.dossier)_"; $mien = "Mod_$($dossiers[$m.id])_"; $attendus = @{}
    foreach ($n in @($m.reglages | Where-Object { $_ })) { if ($n.StartsWith($sien) -and $n -match '^Mod_[^\\/:*?"<>|]+\.xml$') { $attendus[$mien + $n.Substring($sien.Length)] = Join-Path $dr "Config\$n" } }
    foreach ($n in $attendus.Keys) {
        $c = Join-Path $config $n; if ((Test-Path -LiteralPath $c) -and (Lire-Sha $c) -eq (Lire-Sha $attendus[$n])) { continue }
        Sauver $c; $modifie = $true; Copy-Item -LiteralPath $attendus[$n] -Destination $c -Force; $nb++; if (-not $changes.Contains($m.nom)) { $changes.Add($m.nom) }
    }
    # Un fichier que Raysor n'a pas : chez lui le mod est sur ses valeurs par défaut. Mis de côté dans la sauvegarde.
    foreach ($f in [IO.Directory]::GetFiles($config, "$mien*.xml")) {
        if ($attendus.ContainsKey([IO.Path]::GetFileName($f))) { continue }
        Sauver $f; $modifie = $true; [IO.File]::Delete($f); $nb++; if (-not $changes.Contains($m.nom)) { $changes.Add($m.nom) }
    }
}
if ($man.hugslib) {
    $c = Join-Path $Donnees 'HugsLib\ModSettings.xml'; $s = Join-Path $dr 'HugsLib-ModSettings.xml'
    if (-not (Test-Path -LiteralPath $c) -or (Lire-Sha $c) -ne (Lire-Sha $s)) { Sauver $c; $modifie = $true; New-Item -ItemType Directory -Force -Path (Split-Path $c) | Out-Null; Copy-Item -LiteralPath $s -Destination $c -Force; $nb++; $changes.Add('HugsLib') }
}
if ($nb) { Dire "Réglages : $nb fichier(s) alignés sur ceux de Raysor ($($changes -join ', '))." Green } else { Dire 'Réglages : déjà identiques.' }
if (Test-Path -LiteralPath $sauvegarde) { Dire "Tes anciens fichiers sont gardés dans : $sauvegarde" DarkGray }

# ---- Verdict : le contrôle d'avant-partie relit tout, fichier par fichier ----
Dire 'Vérification de tous les mods...'
$sortie = Join-Path $tempo 'ecarts.json'
$texte = & $controle -Reference $refVoulue -Jeu $Jeu -Donnees $Donnees -Atelier @($Bibliotheques | ForEach-Object { Join-Path $_ 'steamapps\workshop\content\294100' }) -Sortie $sortie 6>&1
$code = $LASTEXITCODE
if (-not (Test-Path -LiteralPath $sortie)) { $problemes.Add("La vérification n'a pas pu se faire : $(($texte | ForEach-Object { "$_".Trim() } | Where-Object { $_ }) -join ' ')") }
else {
    $conseil = @{ 'Jeu' = 'Mets RimWorld à jour dans Steam. Si tu l''es déjà, Raysor doit mettre à jour le sien et republier.'; 'DLC' = 'Demande à Raysor une session avec les extensions que vous avez tous.'
        'Versions' = 'Désabonne-toi puis réabonne-toi à ce mod dans Steam, puis relance.'; 'Mods absents' = ''; 'Mods en trop' = ''; 'Ordre' = ''; 'Réglages' = 'Relance Installer.bat.' }
    foreach ($e in @(([IO.File]::ReadAllText($sortie) | ConvertFrom-Json).ecarts | Where-Object { $_ })) {
        if ($e.id -and $dejaDit.ContainsKey($e.id)) { continue }
        $m = $paquetMods | Where-Object { $_.id -eq $e.id }
        $aide = if ($m) { "Supprime le dossier « $($m.dossier) » de Mods, puis relance Installer.bat." } else { $conseil[$e.groupe] }
        $problemes.Add("$($e.texte.Substring(0, 1).ToUpper() + $e.texte.Substring(1)). $aide".Trim())
    }
    if ($code -ne 0 -and $problemes.Count -eq 0) { $problemes.Add('Le contrôle trouve encore un écart. Relance Installer.bat.') }
}
Nettoyer; Dire ''
if ($problemes.Count -eq 0) { Dire 'Prêt : même jeu, mêmes mods, même ordre, mêmes versions et mêmes réglages que Raysor.' Green; exit 0 }
Dire 'PAS ENCORE PRÊT. Reste à régler avant de jouer :' Yellow
$i = 0; foreach ($p in $problemes) { $i++; Dire "  $i. $p" Yellow }
Dire ''; Dire 'Puis relance Installer.bat, RimWorld fermé, jusqu''à « Prêt ».' Yellow
exit 1
