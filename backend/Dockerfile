FROM node:20-alpine
WORKDIR /app

# Install dependencies
COPY package.json package-lock.json* ./
RUN npm ci --omit=dev || npm i --omit=dev

# Copy source
COPY src ./src

ENV PORT=8080
EXPOSE 8080
CMD ["node","src/index.js"]



