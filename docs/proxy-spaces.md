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

Avec l’archive précompilée décompressée dans Téléchargements, ouvre Terminal
et lance la commande suivante. Node.js et Git sont inutiles pour cette méthode.

```bash
bash "$HOME/Downloads/ego-proxy-macos/install.sh"
```

Pour compiler depuis le dépôt, utilise Node.js 22 ou plus récent et lance
ces commandes à la racine du dépôt.

```bash
cd package/ego-browser
npm ci
npm run build
bash scripts/macos-proxy/install.sh
```

Le script installe le lanceur dans `~/.local/bin`, le SDK du fork dans
`~/.local/share/ego-proxy` et la compétence `ego-proxy` dans les répertoires
de compétences de Codex, Claude Code et des agents compatibles. Il conserve
la commande `ego-browser` habituelle. Le lanceur sélectionne le navigateur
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
