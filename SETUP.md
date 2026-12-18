# Book Reader app: Setup (step by step)

## 1. Tools install cheyandi
- Flutter SDK: https://docs.flutter.dev/get-started/install
- Node.js, tarvata: `npm i -g firebase-tools`
- `dart pub global activate flutterfire_cli`

## 2. Project ready cheyandi
Ee folder lo terminal open chesi:
```
flutter create --project-name book_reader .
flutter pub get
```
(Idi android / ios / web folders create chestundi. `lib/main.dart` and `pubspec.yaml` ni overwrite cheyakandi.)

## 3. Firebase project
1. https://console.firebase.google.com lo kotha project create cheyandi.
2. **Authentication** > Sign-in method: **Email/Password** and **Phone** enable cheyandi.
3. **Firestore Database** create cheyandi (production mode).
4. **Storage** enable cheyandi. (Storage ki Blaze plan kavachu; free quota lo ne untundi.)
5. Terminal lo: `flutterfire configure` (project select cheyandi). Idi `lib/firebase_options.dart` create chestundi.

## 4. Rules deploy
Console lo: Firestore > Rules lo `firestore.rules` paste cheyandi. Storage > Rules lo `storage.rules` paste cheyandi. Publish.

## 5. Web ki CORS (PDF web lo open avvadaniki must)
```
gsutil cors set cors.json gs://YOUR_BUCKET_NAME
```
(Bucket name Storage page lo untundi, e.g. `myproject.firebasestorage.app`.)

## 6. Run
```
flutter run -d chrome
```
Android phone: `flutter run`

## 7. Meeru Admin avvadam
1. App lo account create cheyandi.
2. Firebase Console > Authentication lo mee **User UID** copy cheyandi.
3. Firestore lo collection `admins` create chesi, document ID = mee UID (e.g. field `ok: true`) add cheyandi.
4. App refresh cheyandi. Ippudu Pending and Reports tabs kanipistayi.

## 8. Publish
- Web: `flutter build web` tarvata `firebase init hosting` and `firebase deploy`
- Android: `flutter build appbundle` (Play Store). Phone OTP kosam Firebase lo app **SHA-1 / SHA-256** add cheyyali.
- iPhone: Mac + Xcode kavali. `flutter build ipa`

## Settings marchadam
- PDF size limit: `maxPdfBytes` (main.dart) and `storage.rules`
- Max books per user: `maxBooksPerUser`
- Approval vaddu anukunte: `firestore.rules` lo create rule lo `status == 'pending'` ni `'approved'` ga marchandi, `main.dart` lo `'status': ... 'pending'` ni `'approved'` ga marchandi.
