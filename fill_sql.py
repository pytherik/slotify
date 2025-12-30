#!/usr/bin/env python3

import os
import re
import sys

# Abhängigkeiten installieren:
# pip install mysql-connector-python mutagen

try:
    import mysql.connector as mysql
except ImportError:
    try:
        import MySQLdb
        # MySQLdb hat eine etwas andere API
        import MySQLdb as mysql_module
        
        class MySQLWrapper:
            @staticmethod
            def connect(**kwargs):
                # MySQLdb nutzt 'db' statt 'database'
                if 'database' in kwargs:
                    kwargs['db'] = kwargs.pop('database')
                return mysql_module.connect(**kwargs)
        
        mysql = MySQLWrapper()
    except ImportError:
        print("Fehler: Kein MySQL-Treiber gefunden.")
        print("Bitte installiere einen Treiber: pip install mysql-connector-python")
        sys.exit(1)

try:
    from mutagen.mp3 import MP3
except ImportError:
    print("Fehler: 'mutagen' Modul nicht gefunden.")
    print("Bitte installieren: pip install mutagen")
    sys.exit(1)

# Datenbankverbindung herstellen
try:
    con = mysql.connect(
        user=os.getenv("DB_USER", "root"),
        password=os.getenv("DB_PASSWORD", "root"),
        host=os.getenv("DB_HOST", "127.0.0.1"),
        database=os.getenv("DB_NAME", "slotify"),
        ssl_disabled=True
    )
except Exception as e:
    print(f"Fehler bei der Datenbankverbindung: {e}")
    sys.exit(1)

cursor = con.cursor()

img_extensions = [".jpg", ".png", ".JPG", "jpeg", "JPEG", ".gif"]
audio_extensions = [".mp3", ".MP3"]

# Pfad zur Musikbibliothek bestimmen
# Standardmäßig im 'Music' Ordner im aktuellen Projektverzeichnis suchen
project_root = os.path.dirname(os.path.abspath(__file__))
default_path = os.path.join(project_root, 'Music')

# Über Umgebungsvariable überschreibbar
path = os.getenv("MUSIC_PATH", default_path)

print(f"Suche nach Musik in: {path}")

if not os.path.exists(path):
    print(f"Warnung: Der Pfad '{path}' existiert nicht.")
    print("Bitte stelle sicher, dass der Ordner 'Music' im Projektverzeichnis existiert oder setze die Umgebungsvariable MUSIC_PATH.")
    sys.exit(1)

g, art, alb, track_nr = 1, 1, 1, 1
genre_list = []
artists_list = []
album_list = []
songs_list = []

try:
    genres = sorted(os.listdir(path))
except OSError as e:
    print(f"Fehler beim Lesen des Verzeichnisses: {e}")
    sys.exit(1)

for genre in genres:
    if not genre.startswith("."):
        if genre == "Folk":
            continue
            
        # Web-Pfad für Bilder (immer forward slashes)
        image_path = f"assets/images/genres/{genre.lower()}.jpg"
        
        cursor.execute(f"INSERT INTO genres VALUES(NULL, '{genre}', '{image_path}')")
        genre_list.append(genre)
        
        artists_path = os.path.join(path, genre)
        if not os.path.isdir(artists_path):
            continue
            
        artists = os.listdir(artists_path)
        for artist in artists:
            if not artist.startswith("."):
                albums_path = os.path.join(artists_path, artist)
                if not os.path.isdir(albums_path):
                    continue

                albums = sorted(os.listdir(albums_path))
                current_albums = len(album_list)
                for album in albums:
                    songs_path = os.path.join(albums_path, album)
                    if not os.path.isdir(songs_path):
                        continue

                    songs = sorted(os.listdir(songs_path))
                    current = len(songs_list)
                    for song in songs:
                        if not song[-4:] in audio_extensions:
                            continue
                        else:
                            try:
                                duration_path = os.path.join(songs_path, song)
                                audio = MP3(duration_path)
                                length = audio.info.length
                                m = str(int(length // 60))
                                s = str(round(length % 60))
                                if int(s) < 10:
                                    s = "0" + s
                                duration = m + "." + s
                            except Exception as e:
                                duration = "0.00"
                                print(f"Fehler bei Datei {song}: {e}")

                            # Pfad für DB (Web-Format, relative zum Projekt-Root?)
                            # Das Originalskript speicherte "Music/Genre/Artist/Album/Song.mp3"
                            # Wir müssen sicherstellen, dass dies auch unter Windows funktioniert,
                            # wenn der Webserver darauf zugreift.
                            # Wenn die Dateien physisch woanders liegen, muss der Webserver Zugriff haben.
                            # Hier wird angenommen, dass die Struktur im Webroot repliziert wird oder Symlinks existieren.
                            
                            # Wir bauen den Pfad manuell mit Slashes für die DB
                            song_path_db = f"Music/{genre}/{artist}/{album}/{song}"
                            
                            song_path_db = re.sub("'", "''", song_path_db)
                            song_escaped = re.sub("'", "''", song)
                            
                            cursor.execute(f"INSERT INTO songs VALUES(NULL, '{song_escaped[:-4]}', '{art}', '{alb}', '{g}', '{duration}', '{song_path_db}', '{track_nr}', '0')")
                            songs_list.append([g, art, alb, song[:-4], song_path_db, duration])
                            track_nr += 1
                            
                    if len(songs_list) > current:
                        img_path = "assets/images/profile-pics/unknown.jpeg"
                        for song in songs:
                            if song[-4:] in img_extensions:
                                # Bild gefunden
                                img_path = f"Music/{genre}/{artist}/{album}/{song}"
                                img_path = re.sub("'", "''", img_path)
                                break
                        
                        album_escaped = re.sub("'", "''", album)
                        cursor.execute(f"INSERT INTO albums VALUES(NULL, '{album_escaped}', '{art}', '{g}', '{img_path}')")
                        album_list.append([g, art, alb, album])
                        alb += 1
                        track_nr = 1
                        
                if len(album_list) > current_albums:
                    artist_escaped = re.sub("'", "''", artist)
                    cursor.execute(f"INSERT INTO artists VALUES(NULL, '{g}', '{artist_escaped}')")
                    artists_list.append([g, art, artist])
                    art += 1
        g += 1

con.commit()
cursor.close()
con.close()
print("Datenbank erfolgreich befüllt!")
