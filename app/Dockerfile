FROM node:22-alpine
WORKDIR /app
COPY . .
RUN mkdir -p /app/var && chown node:node /app/var
USER node
EXPOSE 8000
CMD ["node", "server.js"]
