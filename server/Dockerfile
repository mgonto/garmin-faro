FROM node:24-alpine
RUN apk add --no-cache ffmpeg
WORKDIR /app
COPY package.json ./
COPY src ./src
USER node
EXPOSE 8787
CMD ["node", "src/main.ts"]
