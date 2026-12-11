# Setting up the community levels (Firebase)

The community levels (accounts, uploading, browsing) are stored in **Firebase**,
Google's app backend. Its free plan ("Spark") is free, always online, and needs no
credit card. Setup takes about 10 minutes and you only do it once.

Until it's set up, the game works as before. The online pages say they aren't set up.

## 1. Make the project

1. Go to <https://console.firebase.google.com> and sign in with a Google account.
2. **Create a project**. Name it, for example, `rewind-levels`. You can turn Google
   Analytics off; it isn't needed.
3. In the project, open **Build → Authentication → Get started**, then **Sign-in
   method → Email/Password → Enable → Save**. Leave "Email link" off.
4. Open **Build → Firestore Database → Create database**. Pick a location near your
   players (it can't be changed later) and start in **production mode**, which
   refuses everything until the rules below are deployed.

## 2. Put the security rules in

The rules in `firebase/firestore.rules` are what makes it secure. Every request is
checked against them on Google's servers.

Either:
- **By hand:** in Firestore, open the **Rules** tab, replace everything with the
  contents of `firebase/firestore.rules`, and press **Publish**.
- **Or with the command-line tool** (already installed on this computer):
  ```
  cd firebase
  firebase login
  firebase deploy --only firestore:rules --project <your-project-id>
  ```

Do this again whenever `firestore.rules` changes.

## 3. Tell the game which project

1. In the Firebase console: **Project settings** (the gear) → **General**.
2. Copy the **Project ID** and the **Web API Key**. If there's no Web API key yet, add a
   web app first (the `</>` button under "Your apps"; any nickname, no hosting).
3. Paste them into `scripts/online/online_config.gd`:
   ```gdscript
   const PROJECT_ID := "rewind-levels-1a2b3"
   const API_KEY := "AIzaSy..."
   ```

These two aren't secrets. Every copy of the game contains them, the way every website
contains its own address. The rules are the protection.

## 4. Recommended extras

- **Lock the key to what the game uses:** in the [Google Cloud console](https://console.cloud.google.com/apis/credentials),
  edit the "Browser key (auto created by Firebase)" → **API restrictions** →
  restrict it to *Identity Toolkit API*, *Token Service API* and *Cloud Firestore
  API*.
- **The confirmation email:** under Authentication → Templates you can change the
  sender name and wording of the "verify your email" message.
- **Reports:** reported levels show up in Firestore under `reports`. Each report's id
  is `<level id>_<account>`. To take a level down, delete it under `levels`.
- **Budget alert:** the free plan can't charge you. If you ever upgrade, set a budget
  alert first.
- **Old rooms (Build together) clean themselves up: nothing to set up.**
  Firestore's own clean-up (TTL policies) needs the paid Blaze plan, so the game does
  it instead:
  - When the host closes a room, the room and all its changes are deleted.
  - If the host's game closes with the room still open, it deletes the room the next
    time it starts.
  - A room nobody has used for a day (`expires` passed; the host's game pushes it back
    while it's open) can be deleted by anyone who was in it. Their games do so when
    they next start.

  Each game remembers the rooms it was in, in `online_rooms.cfg` next to its session.
  A room whose players never open the game again stays: you can delete it by hand
  under `rooms` in the console (its changes are under it, in `ops`).

## What the free plan allows

Per day: 50,000 reads, 20,000 writes, 20,000 deletes. Storage: 1 GiB in total.
Opening the community page costs about 40 reads (one per level shown), and playing a
level costs one more.

**Build together** costs the most: each player in a room asks for new changes every
1.5 seconds (every 4 seconds once nobody has changed anything for 30 seconds), and
each ask is at least one read. Roughly: a 2-player room can run about 12 hours a day,
a 4-player room about 5. That's shared by everyone who plays your copy of the game. If a limit is reached, the online pages stop working until the
next day. The rest of the game is unaffected.

## What's protected, and how

| Rule (enforced by Google's servers) | Where |
|---|---|
| Anyone can browse and download | `levels` read |
| Uploading needs an account with a **confirmed email** | `confirmed()` |
| An upload is always under your **own account and name** | `validLevel` |
| **At most 3 uploads in any hour** per account | `uploads/{uid}` |
| Only the uploader can **remove** a level; nobody can change one | `levels` delete / update |
| Levels have a size limit (300 KB) and a fixed shape | `validLevel` |
| One report per account per level | `reports` |
| Rooms can't be listed: you need the **code** | `rooms` list |
| Only a room's **members** read it or its changes | `isMember()`, `inRoom()` |
| **Joining:** a confirmed account adds only itself, under its own name, **4 at most** | `joining()` |
| Only the host saves the room's snapshot, removes players or closes the room | `hostUpdate()`, delete |
| Each change is signed with your own account and the server's time, and is small | `ops` create |
| Your agreement record (which policy version, when) is yours only | `consents` |
| Deleting your account removes your levels, reports and records | delete rules |

One thing the server **can't** check is that a level is possible. The game only
offers Upload once you've finished exactly that version of the level in a test run,
and the time is uploaded with it. Someone who modified the game could skip that
check, which is what the Report button is for. Every downloaded level is also checked
before it's built (`CustomLevels.sanitize`): only known objects, settings within
their ranges, one start and one exit.

## Testing without a project

`tests/online_test.tscn` runs everything against the **Firebase emulators**: a local
copy of Firebase with the same rules, using a made-up `demo-rewind` project. No
account is needed and nothing goes to the internet. The first run downloads the
emulator (about 60 MB, from Google). It needs Java, which is installed.

```
cd firebase
firebase emulators:exec --only auth,firestore --project demo-rewind "<path to Godot console exe> --headless --path .. res://tests/online_test.tscn"
```
`tests/room_test.tscn` (building together, with six pretend players) runs the same way.
