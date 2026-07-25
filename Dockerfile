# Self-hosted image for the homelab. Upstream ships Vercel build output only
# (apps/backend/vercel.json + vercel-preparation.sh), neither of which produces
# a container, so this builds the Express entrypoint instead.
#
# Two stages, but the runtime copies /app wholesale rather than pruning: pnpm
# workspaces wire node_modules with relative symlinks, and copying subsets
# breaks them. express is a devDependency upstream, so a --prod install would
# drop the server we actually run.
FROM node:24-alpine AS builder

WORKDIR /app

RUN corepack enable

# Lockfile-bearing files first so dependency install caches independently of
# source edits.
# .npmrc is deliberately not copied: it can carry registry tokens, and baking
# one into a layer would ship the credential with the image.
COPY package.json pnpm-lock.yaml pnpm-workspace.yaml ./
COPY packages/core/package.json packages/core/
COPY apps/backend/package.json apps/backend/
COPY apps/frontend/package.json apps/frontend/

RUN pnpm install --frozen-lockfile --ignore-scripts

COPY . .

# The backend imports @stats-organization/github-readme-stats-core from its
# build/ output, which only exists after this runs.
RUN pnpm run build:packages

FROM node:24-alpine AS runtime

WORKDIR /app

RUN corepack enable

ENV NODE_ENV=production \
    PORT=9000

COPY --from=builder /app /app

# Drop root: the process only reads its own source and talks to api.github.com.
USER node

EXPOSE 9000

CMD ["node", "apps/backend/express.js"]
