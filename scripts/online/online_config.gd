class_name OnlineConfig
extends RefCounted
## Which Firebase project the community levels live in. Fill these two in
## from your project (FIREBASE_SETUP.md says where to find them). Left empty,
## the game works as before and the online pages say they aren't set up.
##
## These two aren't secrets: every copy of the game carries them, the way every
## website carries its address. What protects the data is the security rules
## (firebase/firestore.rules), which Google's servers apply to every request.

const PROJECT_ID := "rewind-levels"
const API_KEY := "AIzaSyCmST97FkwwUGWzDPlBwwi64jUdPvrlqHs"   ## the "Web API key"

## The Privacy Policy and Terms of Use (docs/privacy.html and docs/terms.html,
## on the game's website).
const PRIVACY_URL := "https://loic-maccaferri.github.io/Rewind/privacy.html"
const TERMS_URL := "https://loic-maccaferri.github.io/Rewind/terms.html"
## The date of their current version. Change it (to the date at the top of
## both pages) when they change in a way players must accept again: everyone
## who accepted an older version is then asked again before going online.
const POLICY_VERSION := "2026-12-11"
