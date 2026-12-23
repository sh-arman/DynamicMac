import GRDB

/// Migrations are append-only: once a version is released, its SQL never changes.
enum Schema {
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1-clips") { db in
            try db.execute(
                sql: """
                    CREATE TABLE source_app (
                      bundle_id TEXT PRIMARY KEY,
                      name TEXT NOT NULL,
                      capture_policy TEXT NOT NULL DEFAULT 'allow' CHECK (capture_policy IN ('allow','ignore'))
                    );
                    CREATE TABLE blob (
                      sha256 TEXT PRIMARY KEY CHECK (length(sha256) = 64),
                      byte_count INTEGER NOT NULL CHECK (byte_count >= 0),
                      inline_data BLOB,             -- NULL: stored as Blobs/<sha256>
                      created_at REAL NOT NULL
                    );
                    CREATE TABLE clip (
                      id INTEGER PRIMARY KEY,
                      uuid TEXT NOT NULL UNIQUE,
                      kind TEXT NOT NULL CHECK (kind IN ('text','richText','code','url','image','file','color')),
                      origin TEXT NOT NULL CHECK (origin IN ('clipboard','screenshot')),
                      content_hash TEXT NOT NULL UNIQUE,
                      title TEXT NOT NULL,
                      body_text TEXT NOT NULL DEFAULT '',
                      ocr_text TEXT NOT NULL DEFAULT '',
                      ocr_state TEXT NOT NULL DEFAULT 'none' CHECK (ocr_state IN ('none','pending','done','failed')),
                      source_bundle_id TEXT REFERENCES source_app(bundle_id) ON DELETE SET NULL,
                      thumbnail_sha256 TEXT REFERENCES blob(sha256),
                      first_copied_at REAL NOT NULL,
                      last_copied_at REAL NOT NULL,
                      copy_count INTEGER NOT NULL DEFAULT 1 CHECK (copy_count > 0),
                      is_favorite INTEGER NOT NULL DEFAULT 0 CHECK (is_favorite IN (0,1)),
                      pin_order REAL                -- NULL: not pinned
                    );
                    CREATE INDEX clip_recent ON clip(last_copied_at DESC, id DESC);
                    CREATE INDEX clip_kind ON clip(kind, last_copied_at DESC);
                    CREATE INDEX clip_source ON clip(source_bundle_id, last_copied_at DESC);
                    CREATE INDEX clip_thumbnail ON clip(thumbnail_sha256);
                    CREATE INDEX clip_pinned ON clip(pin_order) WHERE pin_order IS NOT NULL;
                    CREATE TABLE clip_representation (
                      clip_id INTEGER NOT NULL REFERENCES clip(id) ON DELETE CASCADE,
                      item_index INTEGER NOT NULL CHECK (item_index >= 0),
                      uti TEXT NOT NULL,
                      blob_sha256 TEXT NOT NULL REFERENCES blob(sha256),
                      PRIMARY KEY (clip_id, item_index, uti)
                    ) WITHOUT ROWID;
                    CREATE INDEX representation_blob ON clip_representation(blob_sha256);
                    CREATE TABLE category (
                      id INTEGER PRIMARY KEY,
                      name TEXT NOT NULL COLLATE NOCASE UNIQUE CHECK (length(name) > 0),
                      symbol TEXT NOT NULL,
                      sort_order REAL NOT NULL
                    );
                    CREATE TABLE clip_category (
                      clip_id INTEGER NOT NULL REFERENCES clip(id) ON DELETE CASCADE,
                      category_id INTEGER NOT NULL REFERENCES category(id) ON DELETE CASCADE,
                      PRIMARY KEY (clip_id, category_id)
                    ) WITHOUT ROWID;
                    CREATE INDEX category_clips ON clip_category(category_id, clip_id);
                    CREATE VIRTUAL TABLE clip_fts USING fts5(
                      title, body_text, ocr_text,
                      content='clip', content_rowid='id', tokenize='trigram'
                    );
                    CREATE TRIGGER clip_fts_insert AFTER INSERT ON clip BEGIN
                      INSERT INTO clip_fts(rowid, title, body_text, ocr_text)
                      VALUES (new.id, new.title, new.body_text, new.ocr_text);
                    END;
                    CREATE TRIGGER clip_fts_delete AFTER DELETE ON clip BEGIN
                      INSERT INTO clip_fts(clip_fts, rowid, title, body_text, ocr_text)
                      VALUES ('delete', old.id, old.title, old.body_text, old.ocr_text);
                    END;
                    CREATE TRIGGER clip_fts_update AFTER UPDATE OF title, body_text, ocr_text ON clip BEGIN
                      INSERT INTO clip_fts(clip_fts, rowid, title, body_text, ocr_text)
                      VALUES ('delete', old.id, old.title, old.body_text, old.ocr_text);
                      INSERT INTO clip_fts(rowid, title, body_text, ocr_text)
                      VALUES (new.id, new.title, new.body_text, new.ocr_text);
                    END;
                    """)
        }
        migrator.registerMigration("v2-tray") { db in
            try db.execute(
                sql: """
                    CREATE TABLE tray_item (
                      id INTEGER PRIMARY KEY,
                      bookmark BLOB,
                      owned_path TEXT,
                      display_name TEXT NOT NULL,
                      uti TEXT NOT NULL,
                      is_pinned INTEGER NOT NULL DEFAULT 0 CHECK (is_pinned IN (0,1)),
                      sort_order REAL NOT NULL,
                      added_at REAL NOT NULL,
                      CHECK ((bookmark IS NULL) <> (owned_path IS NULL))
                    );
                    """)
        }
        migrator.registerMigration("v3-notes") { db in
            try db.execute(
                sql: """
                    CREATE TABLE note (
                      id TEXT PRIMARY KEY,
                      body TEXT NOT NULL CHECK (length(body) > 0),
                      is_pinned INTEGER NOT NULL DEFAULT 0 CHECK (is_pinned IN (0,1)),
                      created_at REAL NOT NULL,
                      changed_at REAL NOT NULL
                    );
                    """)
        }
        migrator.registerMigration("v4-note-folders") { db in
            try db.execute(sql: "ALTER TABLE note ADD COLUMN folder TEXT NOT NULL DEFAULT ''")
        }
        return migrator
    }
}
