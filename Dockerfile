FROM ruby:4.0.10-slim AS base
LABEL org.opencontainers.image.source="https://github.com/nckslvrmn/bar_keep"
LABEL org.opencontainers.image.description="Bar Keep: A simple inventory manager for your home bar"
LABEL org.opencontainers.image.licenses=MIT

WORKDIR /app

ARG RAILS_ENV
ENV RAILS_ENV=${RAILS_ENV:-production}

ENV BUNDLE_WITHOUT=development:test

RUN apt-get update && apt-get install -y --no-install-recommends \
    libjemalloc2 \
    libvips \
    && rm -rf /var/lib/apt/lists/*

FROM base AS build

RUN apt-get update && apt-get install -y --no-install-recommends \
    build-essential \
    && rm -rf /var/lib/apt/lists/*

RUN gem install bundler

COPY Gemfile Gemfile.lock ./
RUN bundle install && rm -rf "${GEM_HOME}/cache"

COPY . .
RUN SECRET_KEY_BASE_DUMMY=1 bundle exec rails assets:precompile

FROM base

COPY --from=build "${GEM_HOME}" "${GEM_HOME}"
COPY --from=build /app /app

RUN chmod +x bin/docker-entrypoint

EXPOSE 3000

ENTRYPOINT ["bin/docker-entrypoint"]
CMD ["bundle", "exec", "puma", "-C", "config/puma.rb"]
