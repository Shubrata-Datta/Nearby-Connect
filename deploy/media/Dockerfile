FROM node:26.1.0-bookworm-slim
RUN apt-get update && apt-get install -y --no-install-recommends ffmpeg ca-certificates \
    && rm -rf /var/lib/apt/lists/*
ENV NODE_ENV=production NEARBY_ENV=staging PORT=10000
WORKDIR /app
COPY --chown=node:node supabase/functions/media ./supabase/functions/media
COPY --chown=node:node supabase/functions/_shared ./supabase/functions/_shared
USER node
EXPOSE 10000
CMD ["node", "supabase/functions/media/gateway.mjs"]
