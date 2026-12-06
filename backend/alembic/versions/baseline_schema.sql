CREATE TABLE public.activity_media (
    id uuid NOT NULL,
    activity_id uuid NOT NULL,
    profile_id uuid NOT NULL,
    kind character varying(16) NOT NULL,
    filename character varying(255) NOT NULL,
    source_asset_id character varying(512),
    sort_order integer DEFAULT 0 NOT NULL,
    captured_at timestamp without time zone,
    created_at timestamp without time zone NOT NULL
);

CREATE TABLE public.connected_account (
    id uuid NOT NULL,
    profile_id uuid NOT NULL,
    provider character varying(32) NOT NULL,
    external_user_id character varying(128),
    display_name character varying(255),
    access_token_encrypted character varying(2048),
    refresh_token_encrypted character varying(2048),
    token_expires_at timestamp without time zone,
    scopes character varying(255),
    cursor jsonb,
    last_synced_at timestamp without time zone,
    created_at timestamp without time zone NOT NULL,
    updated_at timestamp without time zone NOT NULL
);

CREATE TABLE public.forum (
    id uuid NOT NULL,
    title character varying(255) NOT NULL,
    description text,
    date_opened date NOT NULL
);

CREATE TABLE public.forum_message (
    id uuid NOT NULL,
    message text NOT NULL,
    "timestamp" timestamp without time zone NOT NULL,
    profile_id uuid NOT NULL,
    topic_id uuid NOT NULL
);

CREATE TABLE public.forum_topic (
    id uuid NOT NULL,
    title character varying(255) NOT NULL,
    description text,
    timestamp_opened timestamp without time zone NOT NULL,
    forum_id uuid NOT NULL
);

CREATE TABLE public.guide_profile (
    guide_id uuid NOT NULL,
    profile_id uuid NOT NULL
);

CREATE TABLE public.guides (
    id uuid NOT NULL,
    title character varying(255) NOT NULL,
    summary text,
    text text,
    time_updated timestamp without time zone NOT NULL,
    image_url character varying(500)
);

CREATE TABLE public.lfd_jobs (
    id character varying(64) NOT NULL,
    queue character varying(50) DEFAULT 'default'::character varying NOT NULL,
    kind character varying(100) NOT NULL,
    subject character varying(200),
    owner character varying(100),
    payload json NOT NULL,
    progress json,
    result json,
    status character varying(20) NOT NULL,
    error_code character varying(64),
    error text,
    priority integer DEFAULT 0 NOT NULL,
    dedupe_key character varying(200),
    attempts integer DEFAULT 0 NOT NULL,
    max_attempts integer DEFAULT 1 NOT NULL,
    cancel_requested boolean DEFAULT false NOT NULL,
    run_after timestamp with time zone NOT NULL,
    created_at timestamp with time zone NOT NULL,
    updated_at timestamp with time zone NOT NULL,
    started_at timestamp with time zone,
    finished_at timestamp with time zone,
    locked_until timestamp with time zone,
    lease_token character varying(36),
    worker character varying(200)
);

CREATE TABLE public.profiles (
    id uuid NOT NULL,
    email character varying(255) NOT NULL,
    firebase_uid character varying(128),
    "user" character varying(255) NOT NULL,
    full_name character varying(255),
    bio text,
    image_url character varying(500),
    joined_since date NOT NULL,
    trips_done integer NOT NULL,
    km_ridden double precision NOT NULL,
    elevation_done double precision NOT NULL,
    countries_done integer NOT NULL,
    days_ridden integer NOT NULL,
    tiles_done integer NOT NULL,
    location character varying(255)
);

CREATE TABLE public.route_profile (
    route_id uuid NOT NULL,
    profile_id uuid NOT NULL
);

CREATE TABLE public.routes (
    id uuid NOT NULL,
    title character varying(255) NOT NULL,
    subtitle character varying(500),
    summary text,
    intro text,
    text text,
    country character varying(100),
    length double precision,
    elevation double precision,
    difficulty character varying(50),
    time_updated timestamp without time zone,
    image_url character varying(500),
    gpx_url character varying(500),
    latitude double precision,
    longitude double precision,
    category character varying(100),
    gpx_storage_key character varying(500),
    geometry_simplified jsonb,
    distance_m double precision,
    duration_s integer,
    elevation_gain_m double precision,
    elevation_loss_m double precision,
    min_lat double precision,
    max_lat double precision,
    min_lng double precision,
    max_lng double precision,
    waypoints jsonb,
    builder_prefs jsonb,
    elevation_profile jsonb,
    surface_mix jsonb,
    surface_profile jsonb,
    created_at timestamp without time zone NOT NULL,
    story_id uuid
);

CREATE TABLE public.stories (
    id uuid NOT NULL,
    title character varying(255) NOT NULL,
    summary text,
    text text,
    time_updated timestamp without time zone NOT NULL,
    latitude double precision NOT NULL,
    longitude double precision NOT NULL,
    route_id uuid,
    image_url character varying(500),
    route_color character varying(7),
    sort_order integer,
    kind character varying(16) DEFAULT 'travel'::character varying NOT NULL
);

CREATE TABLE public.story_profile (
    story_id uuid NOT NULL,
    profile_id uuid NOT NULL
);

CREATE TABLE public.user_activity (
    id uuid NOT NULL,
    profile_id uuid NOT NULL,
    provider character varying(32) NOT NULL,
    external_id character varying(128) NOT NULL,
    name character varying(255),
    sport_type character varying(64),
    started_at timestamp without time zone,
    duration_s integer,
    elapsed_s integer,
    distance_m double precision,
    elevation_m double precision,
    start_lat double precision,
    start_lng double precision,
    country_code character varying(2),
    min_lat double precision,
    max_lat double precision,
    min_lng double precision,
    max_lng double precision,
    geometry_simplified jsonb,
    elevation_profile jsonb,
    elevation_loss_m double precision,
    hr_profile jsonb,
    power_profile jsonb,
    speed_profile jsonb,
    source_contributions jsonb,
    surface_mix jsonb,
    surface_profile jsonb,
    gpx_storage_key character varying(500),
    content_hash character varying(64),
    duplicate_of_id uuid,
    visibility character varying(16) NOT NULL,
    created_at timestamp without time zone NOT NULL,
    story_id uuid
);

ALTER TABLE ONLY public.activity_media
    ADD CONSTRAINT activity_media_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.connected_account
    ADD CONSTRAINT connected_account_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.forum_message
    ADD CONSTRAINT forum_message_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.forum
    ADD CONSTRAINT forum_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.forum_topic
    ADD CONSTRAINT forum_topic_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.guide_profile
    ADD CONSTRAINT guide_profile_pkey PRIMARY KEY (guide_id, profile_id);

ALTER TABLE ONLY public.guides
    ADD CONSTRAINT guides_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.lfd_jobs
    ADD CONSTRAINT lfd_jobs_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.profiles
    ADD CONSTRAINT profiles_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.route_profile
    ADD CONSTRAINT route_profile_pkey PRIMARY KEY (route_id, profile_id);

ALTER TABLE ONLY public.routes
    ADD CONSTRAINT routes_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.story_profile
    ADD CONSTRAINT store_profile_pkey PRIMARY KEY (story_id, profile_id);

ALTER TABLE ONLY public.stories
    ADD CONSTRAINT stores_pkey PRIMARY KEY (id);

ALTER TABLE ONLY public.activity_media
    ADD CONSTRAINT uq_activity_media_filename UNIQUE (filename);

ALTER TABLE ONLY public.connected_account
    ADD CONSTRAINT uq_connected_account_profile_provider UNIQUE (profile_id, provider);

ALTER TABLE ONLY public.user_activity
    ADD CONSTRAINT uq_user_activity_profile_provider_external UNIQUE (profile_id, provider, external_id);

ALTER TABLE ONLY public.user_activity
    ADD CONSTRAINT user_activity_pkey PRIMARY KEY (id);

CREATE INDEX ix_activity_media_activity_id ON public.activity_media USING btree (activity_id);

CREATE INDEX ix_activity_media_captured_at ON public.activity_media USING btree (captured_at);

CREATE INDEX ix_activity_media_profile_id ON public.activity_media USING btree (profile_id);

CREATE INDEX ix_activity_media_sort_order ON public.activity_media USING btree (sort_order);

CREATE INDEX ix_connected_account_id ON public.connected_account USING btree (id);

CREATE INDEX ix_connected_account_profile_id ON public.connected_account USING btree (profile_id);

CREATE INDEX ix_forum_id ON public.forum USING btree (id);

CREATE INDEX ix_forum_message_id ON public.forum_message USING btree (id);

CREATE INDEX ix_forum_message_profile_id ON public.forum_message USING btree (profile_id);

CREATE INDEX ix_forum_message_topic_id ON public.forum_message USING btree (topic_id);

CREATE INDEX ix_forum_topic_forum_id ON public.forum_topic USING btree (forum_id);

CREATE INDEX ix_forum_topic_id ON public.forum_topic USING btree (id);

CREATE INDEX ix_guides_id ON public.guides USING btree (id);

CREATE INDEX ix_lfd_jobs_claim ON public.lfd_jobs USING btree (queue, status, priority, run_after);

CREATE INDEX ix_lfd_jobs_finished ON public.lfd_jobs USING btree (status, finished_at);

CREATE INDEX ix_lfd_jobs_owner ON public.lfd_jobs USING btree (owner, created_at);

CREATE INDEX ix_lfd_jobs_subject ON public.lfd_jobs USING btree (subject, created_at);

CREATE UNIQUE INDEX ix_profiles_email ON public.profiles USING btree (email);

CREATE UNIQUE INDEX ix_profiles_firebase_uid ON public.profiles USING btree (firebase_uid);

CREATE INDEX ix_profiles_id ON public.profiles USING btree (id);

CREATE INDEX ix_routes_gpx_storage_key ON public.routes USING btree (gpx_storage_key);

CREATE INDEX ix_routes_id ON public.routes USING btree (id);

CREATE INDEX ix_routes_story_id ON public.routes USING btree (story_id);

CREATE INDEX ix_stories_id ON public.stories USING btree (id);

CREATE INDEX ix_stories_sort_order ON public.stories USING btree (sort_order);

CREATE INDEX ix_user_activity_content_hash ON public.user_activity USING btree (content_hash);

CREATE INDEX ix_user_activity_country_code ON public.user_activity USING btree (country_code);

CREATE INDEX ix_user_activity_id ON public.user_activity USING btree (id);

CREATE INDEX ix_user_activity_profile_id ON public.user_activity USING btree (profile_id);

CREATE INDEX ix_user_activity_provider ON public.user_activity USING btree (provider);

CREATE INDEX ix_user_activity_started_at ON public.user_activity USING btree (started_at);

CREATE INDEX ix_user_activity_story_id ON public.user_activity USING btree (story_id);

CREATE UNIQUE INDEX uq_lfd_jobs_active_dedupe ON public.lfd_jobs USING btree (dedupe_key) WHERE ((status)::text = ANY ((ARRAY['pending'::character varying, 'running'::character varying])::text[]));

ALTER TABLE ONLY public.activity_media
    ADD CONSTRAINT activity_media_activity_id_fkey FOREIGN KEY (activity_id) REFERENCES public.user_activity(id) ON DELETE CASCADE;

ALTER TABLE ONLY public.activity_media
    ADD CONSTRAINT activity_media_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.connected_account
    ADD CONSTRAINT connected_account_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.forum_message
    ADD CONSTRAINT forum_message_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.forum_message
    ADD CONSTRAINT forum_message_topic_id_fkey FOREIGN KEY (topic_id) REFERENCES public.forum_topic(id);

ALTER TABLE ONLY public.forum_topic
    ADD CONSTRAINT forum_topic_forum_id_fkey FOREIGN KEY (forum_id) REFERENCES public.forum(id);

ALTER TABLE ONLY public.guide_profile
    ADD CONSTRAINT guide_profile_guide_id_fkey FOREIGN KEY (guide_id) REFERENCES public.guides(id);

ALTER TABLE ONLY public.guide_profile
    ADD CONSTRAINT guide_profile_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.route_profile
    ADD CONSTRAINT route_profile_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.route_profile
    ADD CONSTRAINT route_profile_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.routes(id);

ALTER TABLE ONLY public.routes
    ADD CONSTRAINT routes_story_id_fkey FOREIGN KEY (story_id) REFERENCES public.stories(id) ON DELETE SET NULL;

ALTER TABLE ONLY public.stories
    ADD CONSTRAINT stories_route_id_fkey FOREIGN KEY (route_id) REFERENCES public.routes(id);

ALTER TABLE ONLY public.story_profile
    ADD CONSTRAINT story_profile_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.story_profile
    ADD CONSTRAINT story_profile_story_id_fkey FOREIGN KEY (story_id) REFERENCES public.stories(id);

ALTER TABLE ONLY public.user_activity
    ADD CONSTRAINT user_activity_duplicate_of_id_fkey FOREIGN KEY (duplicate_of_id) REFERENCES public.user_activity(id);

ALTER TABLE ONLY public.user_activity
    ADD CONSTRAINT user_activity_profile_id_fkey FOREIGN KEY (profile_id) REFERENCES public.profiles(id);

ALTER TABLE ONLY public.user_activity
    ADD CONSTRAINT user_activity_story_id_fkey FOREIGN KEY (story_id) REFERENCES public.stories(id) ON DELETE SET NULL;
