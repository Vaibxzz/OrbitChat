# Deploy to Cloud Run (GCP)

Prereqs:
- gcloud CLI authenticated to project `gixx-e9bbb`
- Firestore (Native mode) enabled in chosen region

## 1) Enable APIs
```
gcloud services enable run.googleapis.com firestore.googleapis.com cloudbuild.googleapis.com
```

## 2) Build the container
From `backend/`:
```
gcloud builds submit --tag gcr.io/gixx-e9bbb/secure-chat-backend
```

## 3) Deploy to Cloud Run
```
gcloud run deploy secure-chat-backend \
  --image gcr.io/gixx-e9bbb/secure-chat-backend \
  --platform managed \
  --allow-unauthenticated \
  --region us-central1 \
  --set-env-vars JWT_SECRET=change-me
```

Note: Cloud Run will use the default service account; ensure it has Firestore access (roles/datastore.user).

## 4) Get the URL and configure app
```
gcloud run services describe secure-chat-backend --region us-central1 --format='value(status.url)'
```
Use that URL as API_BASE_URL when running the Flutter app:
```
flutter run -d <android_id> --dart-define=API_BASE_URL=<CLOUD_RUN_URL>
```

For release builds:
```
flutter build appbundle --dart-define=API_BASE_URL=<CLOUD_RUN_URL>
```

