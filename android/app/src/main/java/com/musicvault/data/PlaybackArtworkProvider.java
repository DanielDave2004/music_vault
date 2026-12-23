package com.musicvault.data;

import android.content.ContentProvider;
import android.content.ContentUris;
import android.content.ContentValues;
import android.database.Cursor;
import android.graphics.BitmapFactory;
import android.media.MediaMetadataRetriever;
import android.net.Uri;
import android.os.ParcelFileDescriptor;
import android.provider.MediaStore;

import java.io.FileNotFoundException;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;

/** Supplies local artwork to the app's media service, one requested track at a time. */
public final class PlaybackArtworkProvider extends ContentProvider {
    @Override
    public boolean onCreate() {
        return true;
    }

    @Override
    public ParcelFileDescriptor openFile(Uri uri, String mode) throws FileNotFoundException {
        if (!"r".equals(mode)) {
            throw new FileNotFoundException("Artwork is read-only");
        }
        return openPipeHelper(uri, getType(uri), null, uri,
                (pipe, request, type, options, source) -> {
                    try (OutputStream out = new ParcelFileDescriptor.AutoCloseOutputStream(pipe)) {
                        byte[] picture = embeddedPicture(source);
                        if (picture != null) {
                            out.write(picture);
                            return;
                        }
                        try (InputStream icon = getContext().getAssets().open("music_vault.png")) {
                            byte[] buffer = new byte[8192];
                            int count;
                            while ((count = icon.read(buffer)) != -1) {
                                out.write(buffer, 0, count);
                            }
                        }
                    } catch (IOException ignored) {
                        // The player may close the pipe early when skipping a track.
                    }
                });
    }

    private byte[] embeddedPicture(Uri source) {
        MediaMetadataRetriever reader = new MediaMetadataRetriever();
        try {
            Uri track = ContentUris.withAppendedId(
                    MediaStore.Audio.Media.EXTERNAL_CONTENT_URI, ContentUris.parseId(source));
            reader.setDataSource(getContext(), track);
            byte[] picture = reader.getEmbeddedPicture();
            if (picture != null && picture.length > 0) {
                BitmapFactory.Options bounds = new BitmapFactory.Options();
                bounds.inJustDecodeBounds = true;
                BitmapFactory.decodeByteArray(picture, 0, picture.length, bounds);
                if (bounds.outWidth > 0 && bounds.outHeight > 0) return picture;
            }
        } catch (RuntimeException ignored) {
            // Missing or unreadable MP3 metadata uses the bundled icon.
        } finally {
            try {
                reader.release();
            } catch (IOException | RuntimeException ignored) {
                // Cleanup must not interrupt playback.
            }
        }
        return null;
    }

    @Override public String getType(Uri uri) { return "image/*"; }
    @Override public Cursor query(Uri uri, String[] columns, String selection,
            String[] args, String order) { return null; }
    @Override public Uri insert(Uri uri, ContentValues values) { throw new UnsupportedOperationException(); }
    @Override public int update(Uri uri, ContentValues values, String where,
            String[] args) { throw new UnsupportedOperationException(); }
    @Override public int delete(Uri uri, String where, String[] args) {
        throw new UnsupportedOperationException();
    }
}
