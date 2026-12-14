local Config = {}

Config.APP_NAME = "YouTubeMusicRBLX"
Config.VERSION = "1.0.0"

-- Replaced automatically by scripts/build-loader.mjs after worker deploy
Config.WORKER_URL = "__WORKER_URL__"
Config.CLIENT_KEY = "__CLIENT_KEY__"

-- Dev-only escape hatch. Production leaves this empty so every audio byte goes
-- through the Cloudflare Worker -> free Render transcoder. Set to
-- "http://127.0.0.1:8788" only while running tools/transcode/server.mjs locally.
Config.TRANSCODE_URL = ""

Config.ROOT_DIR = "YouTubeMusicRBLX"
Config.CACHE_DIR = Config.ROOT_DIR .. "/Cache"
Config.ICONS_DIR = Config.CACHE_DIR .. "/icons"
Config.THUMBS_DIR = Config.CACHE_DIR .. "/thumbs"
Config.MEDIA_DIR = Config.CACHE_DIR .. "/media"
Config.MUSICS_DIR = Config.ROOT_DIR .. "/Musics"
Config.VIDEOS_DIR = Config.ROOT_DIR .. "/Videos"
Config.DATA_FILE = Config.ROOT_DIR .. "/Data.json"

Config.TOGGLE_KEY = Enum.KeyCode.RightShift

return Config
