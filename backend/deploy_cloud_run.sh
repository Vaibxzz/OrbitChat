#!/usr/bin/env bash
set -euo pipefail

PROJECT_ID="gixx-e9bbb"
REGION="us-central1"
SERVICE="secure-chat-backend"
IMAGE="gcr.io/${PROJECT_ID}/${SERVICE}"

gcloud services enable run.googleapis.com firestore.googleapis.com cloudbuild.googleapis.com --project ${PROJECT_ID}

gcloud builds submit --tag ${IMAGE} --project ${PROJECT_ID}

gcloud run deploy ${SERVICE} \
  --image ${IMAGE} \
  --platform managed \
  --allow-unauthenticated \
  --region ${REGION} \
  --project ${PROJECT_ID} \
  --set-env-vars JWT_SECRET=${JWT_SECRET:-change-me}

echo "Service URL:"
gcloud run services describe ${SERVICE} --region ${REGION} --project ${PROJECT_ID} --format='value(status.url)'



