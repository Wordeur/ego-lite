# Une instance d’ego-lite avec plusieurs Spaces sous proxy sur macOS

La commande `ego-proxy` utilise une seule instance dédiée nommée
`wordeur-proxy`. Chaque appel à `createTaskSpace` avec l’option `proxy` crée
un profil distinct dans cette instance. Le premier onglet et les suivants
utilisent le proxy de ce profil. Les sessions du navigateur habituel restent
séparées.

## Installer le fork

Utilise une version récente d’ego-lite sur Mac Intel ou Apple Silicon. Le
lanceur cible les fonctions natives de la version 0.6.6.28. Il utilise
l’application déjà installée ou télécharge l’application officielle dans
`~/Applications` et vérifie sa signature. Si ta version est trop ancienne,
mets-la à jour avant de relancer le contrôle.

Pour installer ou mettre à jour le fork, décompresse l’archive précompilée
`Ego-Proxy-….zip` et ouvre `Installer.command`. Tu peux aussi exécuter
`bash install.sh` dans le dossier décompressé. L’archive contient les deux
versions du module macOS, pour Intel et Apple Silicon. Le script signe
localement le module. La distribution du fork ne bénéficie pas de la
notarisation Apple. L’application ego-lite officielle reste intacte.

Pour ajouter la palette à une installation existante depuis l’archive
des **sources GitHub**, ouvre `package/ego-browser/scripts/macos-proxy/Installer.command`.
Le script utilise les outils de développement Xcode avec le SDK macOS 14
ou supérieur, compile le module et installe le lanceur. Il réutilise le SDK
ego-proxy installé et laisse les profils en place. Pour exécuter ce script
depuis le Terminal à la racine du dossier décompressé, utilise cette commande.

```bash
bash package/ego-browser/scripts/macos-proxy/Installer.command
```

Pour compiler depuis le dépôt, utilise Node.js 22 ou plus récent et les
outils de développement Xcode avec le SDK macOS 14 ou supérieur. Lance ces
commandes à la racine du dépôt.

```bash
cd package/ego-browser
npm ci
npm run build
bash scripts/macos-proxy/install.sh
```

Le script installe le lanceur dans `~/.local/bin`, le SDK du fork dans
`~/.local/share/ego-proxy` et la compétence `ego-proxy` dans les répertoires
de compétences de Codex, Claude Code et des agents compatibles. Le skill
`/ego-browser` est aussi installé pour utiliser cette instance dédiée.
Les anciens skills sont sauvegardés dans `~/.local/share/ego-proxy/skill-backups`.
Recharge les skills ou ouvre une nouvelle conversation après l’installation.
La commande `ego-proxy skill` permet de charger le guide immédiatement.
La commande `ego-browser` habituelle est conservée. Le lanceur sélectionne le navigateur
avec `--ego-server-name` et charge ce SDK avec `--sdk-path`.

L’installation ouvre l’instance dédiée et lance un contrôle. Si une fenêtre
d’accueil apparaît, termine la configuration sans importer tes données
personnelles, puis relance le contrôle.

```bash
"$HOME/.local/bin/ego-proxy" check
```

Le contrôle ouvre deux Spaces temporaires et charge la même adresse
`.invalid` dans chacun. Deux serveurs HTTP locaux répondent sans transmettre
les requêtes. Le résultat attendu est
`OK: two Spaces reached different local HTTP proxies.`. Le contrôle ferme les
Spaces et tente de supprimer leurs profils temporaires. Il ne teste pas
la disponibilité de tes propres serveurs proxy.

## Rechercher un onglet avec ⌘T

Dans la fenêtre de l’instance dédiée, appuie sur **⌘T**. Lors de la première
utilisation, autorise **Ego Palette** à contrôler **ego lite** dans macOS.
Si nécessaire, retrouve l’autorisation dans Réglages Système → Confidentialité
et sécurité → Automatisation. Le module accompagne le lanceur et s’arrête
avec l’instance. Les changements s’appliquent sans recharger le skill.

La palette s’ouvre en mode **Compacte**. Clique sur les deux curseurs à
gauche d’**Échap**, ou appuie sur **⌘,** pour ouvrir **Options**. Choisis
**Avec aperçu** pour afficher le titre, le site, le chemin et la fenêtre
de l’onglet sélectionné. Ce choix est conservé sur le Mac.

À chaque ouverture, **Space actif** limite les résultats à la fenêtre
au premier plan. Clique sur **Tous les Spaces** pour conserver ta saisie
et interroger l’instance `wordeur-proxy`. Même sans texte, les résultats
sont regroupés par Space, dans l’ordre alphabétique, avec un en-tête par groupe.
Recherche par nom de Space, titre ou adresse si elle est disponible.

- Clique sur un résultat ou appuie sur **Entrée** pour retrouver son
  onglet. Les titres de groupe restent hors de la zone sélectionnable.
  Pour les Spaces sous contrôle utilisateur, ego-lite peut fournir
  uniquement des titres récents.
- **Accès direct** regroupe les onglets que macOS peut activer par leur
  identifiant. Clique sur un onglet pour afficher sa fenêtre et le
  sélectionner. Un onglet peut figurer
  dans les deux listes. Un titre identique dans deux profils ne suffit
  jamais à déterminer quel onglet activer.
- **Fermés récemment** suit le même filtre de fenêtres que **Accès direct**.

| Action | Résultat |
| --- | --- |
| Saisir une adresse et valider | Ouvrir un nouvel onglet dans le Space de départ, même si un onglet correspond |
| Saisir plusieurs mots | Filtrer par titre, adresse et nom de fenêtre, sans distinction de casse ou d’accents |
| ↑ ou ↓ | Changer la sélection |
| Entrée ou clic | Exécuter l’action sélectionnée puis fermer la palette |
| ⌘ Entrée | Ouvrir directement une adresse ou rechercher le texte libre sur Google |
| Échap | Annuler sans ouvrir d’onglet |

### Changer de Space sur Mac (expérimental)

Le raccourci **⌥S** doit ouvrir la vue d’ensemble dans ego-lite.
La palette l’envoie uniquement à l’instance dédiée au premier plan.

Depuis la version 1.8, **⌘T → Options** indique si macOS autorise le
processus actif à utiliser l’accessibilité et à envoyer des clics et des
raccourcis. Le contrôle est silencieux. En cas de refus, la palette garde
ta recherche et affiche les actions disponibles. Un clic sur un onglet
ne redemande pas l’autorisation.

1. Clique sur **Ouvrir Accessibilité** dans les options, ou ouvre Réglages
   Système → Confidentialité et sécurité → Accessibilité.
2. Active **Ego Palette**. Si elle est déjà cochée mais que l’accès reste
   refusé, retire uniquement son ancienne entrée avec le bouton **−**.
   Clique sur **+**, puis sur **⌘⇧G** et saisis
   `~/.local/share/ego-proxy/Ego Palette.app`. Ajoute et active cette copie.
   Le bouton **Afficher l’app dans le Finder** montre la copie en cours.
3. Rouvre **⌘T → Options** pour vérifier le résultat. Au besoin, relance
   uniquement la palette avec `~/.local/bin/ego-proxy palette off` puis
   `~/.local/bin/ego-proxy palette on`.

Par défaut, le module est signé localement sans certificat. Après une
modification du code, macOS peut ne plus reconnaître l’autorisation de
l’ancienne version. L’installateur conserve le module si le contenu signé
est identique. Si tu utilises déjà un certificat de signature de code,
tu peux définir `EGO_PALETTE_SIGN_IDENTITY` avec son nom ou son empreinte
avant chaque installation pour signer avec la même identité.

Si macOS expose au moins deux cartes identifiables, la palette tente de
sélectionner celle qui porte le nom exact du Space.

**Si la vue des cartes reste ouverte**, à partir de macOS 14, ouvre
**⌘T → Options → Repérer les Spaces à l’écran**. Autorise Ego Palette dans
Réglages Système → Confidentialité et sécurité → Enregistrement de l’écran
et de l’audio système. Si macOS demande de relancer le module, utilise
`~/.local/bin/ego-proxy palette off` puis `~/.local/bin/ego-proxy palette on`.
Vérifie que la case reste cochée. Cette option fonctionne aussi en mode compact.

Ce mode utilise Apple Vision en local pour chercher le nom exact sous une
vignette. Il remplace la tentative de sélection par Accessibilité, qui reste
nécessaire pour envoyer le raccourci et le clic. La palette traite jusqu’à
deux captures de la fenêtre d’ego-proxy, uniquement sur demande de changement
de Space. Les captures peuvent inclure les aperçus des pages. Elles ne sont
ni sauvegardées ni transmises. La sélection exige un compteur de Spaces en
haut de la fenêtre et un nom unique, visible et stable. Les noms tronqués,
les cartes hors écran et certaines langues peuvent empêcher la détection.
Une mauvaise reconnaissance peut aussi afficher un autre Space.

Si la sélection automatique échoue, clique toi-même sur la carte souhaitée
dans les 12 secondes suivant le clic initial. La palette vérifie alors
les onglets de la nouvelle fenêtre au
premier plan par Automatisation. Elle cherche le titre exact et, si elle la
connaît, l’adresse exacte. Les doublons, les onglets renommés et les résultats
périmés peuvent empêcher la sélection. Revenir à **⌘T** ou changer
d’application annule l’attente.

Pour tester, donne des noms différents à deux Spaces et choisis un onglet
au titre unique dans le second. Depuis le premier, lance **⌘T**, clique sur
**Tous les Spaces**, puis sélectionne l’onglet à retrouver. Vérifie que le
Space attendu apparaît et que l’onglet d’origine est actif.

La commande `~/.local/bin/ego-proxy switch-status` indique le dernier
résultat local sans enregistrer le nom des Spaces, les titres ou les URL.

| Résultat | Signification |
| --- | --- |
| `automatic` ou `assisted` | L’onglet actif a été vérifié après le choix automatique ou manuel de la carte |
| `accessibility-required` | macOS ne reconnaît pas l’accès de la copie en cours. Vérifie **⌘T → Options** |
| `event-access-required` | L’accès est reconnu, mais macOS bloque l’envoi de clics ou de raccourcis. Relance la palette et vérifie l’entrée Accessibilité |
| `choose-space` | Choisis la carte ou active la reconnaissance visuelle pour la prochaine tentative |
| `manual-name` | Le nom est absent ou dupliqué. Renomme le Space dans ego-lite |
| `vision-permission` | Autorise l’enregistrement de l’écran pour Ego Palette |
| `vision-no-overview` | Le compteur de Spaces n’a pas été reconnu |
| `vision-no-label` ou `vision-ambiguous` | Le nom ne correspond pas à une seule légende lisible |
| `vision-window`, `vision-unstable` ou `vision-surface` | La fenêtre ou la cible du clic n’a pas pu être vérifiée |
| `vision-capture-failed` ou `vision-error` | La capture, la reconnaissance ou la préparation du clic a échoué |
| `overview-timeout` ou `shortcut-failed` | Le sélecteur n’a pas pu être traité dans le délai |
| `no-confirmed-switch` | La palette a tenté de sélectionner la carte sans observer de changement des onglets |
| `ambiguous` ou `tab-not-found` | La liste ne permet pas de choisir un seul onglet |
| `unconfirmed` ou `activation-failed` | Vérifie l’autorisation Automatisation et l’onglet actif |

### Si « Accès non reconnu » persiste après activation

Garde l’application installée pour préserver son identité de signature.
Laisse ego-proxy et sa palette en marche. Depuis le dossier
`package/ego-browser/scripts/macos-proxy` du dépôt, lance
`bash repair-accessibility.sh` pour contrôler l’installation sans la modifier.
Ce diagnostic vérifie la signature et les copies en cours d’exécution.
Seul le processus de la palette peut confirmer son accès effectif.

Si la case est cochée mais que la palette affiche toujours « Accès non
reconnu », ferme Réglages Système et utilise cette commande dans Terminal
avec ton compte habituel.

```bash
bash repair-accessibility.sh --reset
```

Le script arrête la palette puis utilise `tccutil` pour effacer uniquement
la décision **Accessibilité** de `fr.wordeur.ego-palette`. Il ne réinstalle
rien et ne peut pas accorder l’autorisation à ta place. Si macOS refuse,
le script tente de relancer la palette et s’arrête sans élargir la portée
de la réinitialisation.

Le Finder affiche l’application à ajouter. Dans Accessibilité, clique sur
**+**, sélectionne cette copie puis active-la. Reviens dans Terminal et
appuie sur Entrée pour relancer la palette. Dans **⌘T → Options**, vérifie
que « Changement de Space autorisé par macOS » apparaît. Si le message
persiste, relève la sortie du script et de `~/.local/bin/ego-proxy switch-status`
après un nouvel essai. Ne répète pas la réinitialisation.

### Adresses et historique

La palette reconnaît les adresses HTTP et HTTPS, les domaines sans
préfixe, les adresses IP et `localhost`. Par exemple, `example.org/a?q=1`
ouvre `https://example.org/a?q=1`. Une adresse complète conserve son
protocole, son port, son chemin, ses paramètres et son fragment.

**Fermés récemment** conserve en mémoire jusqu’à 20 adresses web pour
l’ensemble de la session, sans doublon dans une même fenêtre. Sélectionne une adresse pour la rouvrir dans sa fenêtre d’origine
avec son profil et son proxy. Les fenêtres fermées, les onglets privés,
les URL avec identifiants et les pages internes sont exclus.

Après la première ouverture de la palette, le module compare les onglets
à chaque invocation, après une nouvelle navigation et environ toutes les
quatre secondes quand l’instance dédiée est au premier plan et la palette
masquée. Il peut manquer un onglet ouvert puis fermé entre deux relevés.
La liste est vide au démarrage et disparaît quand le module quitte.
Pour vérifier la version du module, lance `~/.local/bin/ego-proxy version`.

La palette actualise les fenêtres à chaque ouverture et la liste des
Spaces à chaque clic sur **Tous les Spaces**. Si la lecture échoue, clique
à nouveau pour réessayer. Les fenêtres privées restent séparées et
n’interrogent jamais la liste des Spaces. Si ego-lite ne transmet pas
de nom de fenêtre, la palette affiche « Fenêtre » et un numéro. Elle ne
demande jamais le contrôle d’un Space.

À partir de macOS 14, tu peux aussi cocher **Afficher les miniatures des
onglets visités**. Cette option demande l’autorisation d’enregistrer l’écran.
Le module capture uniquement la fenêtre active de l’instance dédiée à
l’ouverture de la palette ou à l’activation de l’option. Une miniature
montre le dernier état capturé, y compris les éléments visibles de la
fenêtre. Les onglets jamais capturés affichent la fiche du site. Jusqu’à
24 miniatures restent en mémoire, hors navigation privée. Désactiver
l’option ou quitter le module les efface. Le filtrage est local et le
module ne contacte pas les sites pour générer les aperçus.

Pour retrouver le raccourci d’origine, exécute la première commande.
La seconde réactive la palette.

```bash
"$HOME/.local/bin/ego-proxy" palette off
"$HOME/.local/bin/ego-proxy" palette on
```

## Lancer deux Spaces

Dans une nouvelle conversation, demande à ton agent d’utiliser la compétence
`ego-proxy` et précise le nom de chaque Space et son proxy. Dans Terminal,
remplace les adresses et ports de cet exemple par ceux de tes proxys.

```bash
"$HOME/.local/bin/ego-proxy" nodejs <<'JS'
const nord = await createTaskSpace("Nord", {
  proxy: { scheme: "http", host: "127.0.0.1", port: 8101 }
})
const sud = await createTaskSpace("Sud", {
  proxy: { scheme: "socks5", host: "127.0.0.1", port: 8102 }
})
await nord.page("p1").goto("https://example.com")
await sud.page("p1").goto("https://example.org")
JS
```

Le champ `scheme` accepte `http` par défaut, `https` et `socks5`. Le champ
`host` contient uniquement le nom d’hôte ou l’adresse IP. Le port est un
nombre de 1 à 65535. Pour un proxy authentifié, privilégie la fenêtre de
connexion du navigateur. Les champs facultatifs `username` et `password`
peuvent aussi provenir d’un gestionnaire de secrets. Évite de les écrire
dans la conversation, le script ou les journaux.

Le SDK configure le profil avec le repli en connexion directe désactivé.
Il vérifie les paramètres enregistrés avant de créer le Space. Si l’opération
échoue, il tente de supprimer le profil neuf. Les règles réseau du navigateur
restent applicables, y compris les exceptions locales. Le proxy ne couvre
pas les requêtes Node.js de l’agent ni les autres applications.

## Reprendre un Space ou réutiliser un profil

```bash
"$HOME/.local/bin/ego-proxy" nodejs <<'JS'
const nord = await useTaskSpace("Nord")
console.log(await nord.page("p1").title())
JS
```

Utilise toujours `ego-proxy` pour retrouver ces Spaces. Un appel avec
`proxy` crée un profil neuf, même si deux Spaces indiquent la même adresse.
Le profil nommé `Proxy · Nord` conserve ses cookies et sa configuration après
`await nord.finish({ keep: [] })`. Pour réutiliser ce profil, vérifie ses
paramètres dans ego-lite, repère son identifiant avec `await profiles()`,
puis passe uniquement `{ profileId }` au prochain `createTaskSpace`.
Modifier le proxy d’un profil affecte tous ses Spaces.

L’instance conserve ses données dans
`~/Library/Application Support/Wordeur/ego-proxy`. Tu peux supprimer les
profils inutiles depuis le gestionnaire de profils de cette instance.
La suppression efface aussi leurs données de navigation.

[Notes de version d’ego-lite](https://lite.ego.app/changelog) ·
[Instances nommées sur macOS](https://github.com/citrolabs/ego-lite/issues/150) ·
[Interface native](native-bindings-api.md#profile-proxies)
