// This is free and unencumbered software released into the public domain.
//
// Anyone is free to copy, modify, publish, use, compile, sell, or
// distribute this software, either in source code form or as a compiled
// binary, for any purpose, commercial or non-commercial, and by any
// means.
//
// In jurisdictions that recognize copyright laws, the author or authors
// of this software dedicate any and all copyright interest in the
// software to the public domain. We make this dedication for the benefit
// of the public at large and to the detriment of our heirs and
// successors. We intend this dedication to be an overt act of
// relinquishment in perpetuity of all present and future rights to this
// software under copyright law.
//
// THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND,
// EXPRESS OR IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF
// MERCHANTABILITY, FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT.
// IN NO EVENT SHALL THE AUTHORS BE LIABLE FOR ANY CLAIM, DAMAGES OR
// OTHER LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE,
// ARISING FROM, OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR
// OTHER DEALINGS IN THE SOFTWARE.
//
// For more information, please refer to <https://unlicense.org/>

pub const init_statements = [_][:0]const u8{
    \\PRAGMA foreign_keys = ON;
    ,
    \\CREATE TABLE IF NOT EXISTS visibilities(
    \\  id INTEGER PRIMARY KEY,
    \\  name TEXT UNIQUE NOT NULL
    \\);
    ,
    \\CREATE TABLE IF NOT EXISTS polls(
    \\  id INTEGER PRIMARY KEY,
    \\  expires_at INTEGER,
    \\  expired INTEGER NOT NULL,
    \\  multiple INTEGER NOT NULL,
    \\  votes_count INTEGER NOT NULL,
    \\  voters_count INTEGER,
    \\  options BLOB,
    \\  voted INTEGER NOT NULL,
    \\  own_votes BLOB
    \\);
    ,
    \\CREATE TABLE IF NOT EXISTS statuses(
    \\  id INTEGER PRIMARY KEY,
    \\  status_id TEXT,
    \\  uri TEXT UNIQUE,
    \\  url TEXT UNIQUE,
    \\  content TEXT,
    \\  spoiler_text TEXT,
    \\  created_at INTEGER,
    \\  edited_at INTEGER,
    \\  visibility INTEGER REFERENCES visibilities(id) ON DELETE SET NULL,
    \\  sensitive INTEGER NOT NULL,
    \\  reblogs_count INTEGER NOT NULL,
    \\  favourites_count INTEGER NOT NULL,
    \\  replies_count INTEGER NOT NULL,
    \\  in_reply_to TEXT,
    \\  reblog_created_at INTEGER,
    \\  reblog_edited_at INTEGER,
    \\  language TEXT,
    \\  favourited INTEGER,
    \\  reblogged INTEGER,
    \\  muted INTEGER,
    \\  bookmarked INTEGER,
    \\  pinned INTEGER,
    \\  poll INTEGER REFERENCES polls(id) ON DELETE SET NULL
    \\);
    ,
    \\CREATE TABLE IF NOT EXISTS media(
    \\  id INTEGER PRIMARY KEY,
    \\  media_id TEXT,
    \\  type TEXT,
    \\  url TEXT UNIQUE,
    \\  preview_url TEXT UNIQUE,
    \\  remote_url TEXT UNIQUE,
    \\  description TEXT
    \\);
    ,
    \\CREATE TABLE IF NOT EXISTS status_media(
    \\  id INTEGER PRIMARY KEY,
    \\  status_id INTEGER NOT NULL REFERENCES statuses(id) ON DELETE CASCADE,
    \\  media_id INTEGER NOT NULL REFERENCES media(id) ON DELETE CASCADE
    \\);
    ,
    \\CREATE TABLE IF NOT EXISTS mentions(
    \\  id INTEGER PRIMARY KEY,
    \\  acct_id TEXT UNIQUE,
    \\  username TEXT,
    \\  url TEXT UNIQUE,
    \\  acct TEXT
    \\);
    ,
    \\CREATE TABLE IF NOT EXISTS status_mention(
    \\  id INTEGER PRIMARY KEY,
    \\  status_id INTEGER NOT NULL REFERENCES statuses(id) ON DELETE CASCADE,
    \\  mention_id INTEGER NOT NULL REFERENCES mentions(id) ON DELETE CASCADE
    \\);
    ,
    \\CREATE TABLE IF NOT EXISTS emojis(
    \\  id INTEGER PRIMARY KEY,
    \\  shortcode TEXT,
    \\  url TEXT UNIQUE,
    \\  static_url TEXT UNIQUE,
    \\  visible_in_picker INTEGER NOT NULL,
    \\  category TEXT
    \\);
    ,
    \\CREATE TABLE IF NOT EXISTS status_emoji(
    \\  id INTEGER PRIMARY KEY,
    \\  status_id INTEGER NOT NULL REFERENCES statuses(id) ON DELETE CASCADE,
    \\  emoji_id INTEGER NOT NULL REFERENCES emojis(id) ON DELETE CASCADE
    \\);
    ,
    \\CREATE INDEX IF NOT EXISTS statuses_created_at_index ON statuses(created_at);
    ,
    \\CREATE UNIQUE INDEX IF NOT EXISTS statuses_status_id_index ON statuses(status_id);
    ,
};
