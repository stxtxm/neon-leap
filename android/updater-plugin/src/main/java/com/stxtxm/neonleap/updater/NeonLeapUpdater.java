package com.stxtxm.neonleap.updater;

import android.app.Activity;
import android.content.ClipData;
import android.content.Intent;
import android.content.pm.PackageManager;
import android.net.Uri;
import android.os.Build;
import android.provider.Settings;
import android.util.Log;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

import java.io.File;
import java.io.FileInputStream;
import java.io.FileOutputStream;
import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.Locale;

/**
 * Godot entry point for the in-app updater. Godot downloads and verifies the APK;
 * this plugin stages it in the app cache and opens Android's package installer.
 */
public final class NeonLeapUpdater extends GodotPlugin {
    public static final String PLUGIN_NAME = "NeonLeapUpdater";

    private static final String TAG = "NeonLeapUpdater";
    private static final String APK_MIME = "application/vnd.android.package-archive";
    private static final String UPDATE_DIR = "updates";

    public NeonLeapUpdater(Godot godot) {
        super(godot);
    }

    @Override
    public String getPluginName() {
        return PLUGIN_NAME;
    }

    @UsedByGodot
    public boolean canInstall() {
        Activity activity = getActivity();
        if (activity == null) {
            return false;
        }
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            return activity.getPackageManager().canRequestPackageInstalls();
        }
        return true;
    }

    @UsedByGodot
    public String installApk(String path) {
        final Activity activity = getActivity();
        if (activity == null) {
            return "error:no_activity";
        }
        if (path == null || path.isEmpty()) {
            return "error:missing_path";
        }

        File source = new File(path);
        if (!source.isFile() || source.length() == 0L) {
            return "error:missing_apk";
        }
        if (!source.getName().toLowerCase(Locale.ROOT).endsWith(".apk")) {
            return "error:not_apk";
        }

        if (!canInstall()) {
            openInstallSettings();
            return "permission";
        }

        final File cached;
        try {
            cached = copyToCache(activity, source);
        } catch (IOException exception) {
            Log.e(TAG, "Unable to stage APK", exception);
            return "error:stage_failed";
        }

        final Uri uri = ApkContentProvider.uriFor(activity, cached.getName());
        final Intent intent = new Intent(Intent.ACTION_VIEW);
        intent.setDataAndType(uri, APK_MIME);
        intent.addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION | Intent.FLAG_ACTIVITY_NEW_TASK);
        intent.setClipData(ClipData.newRawUri(cached.getName(), uri));

        PackageManager packageManager = activity.getPackageManager();
        if (intent.resolveActivity(packageManager) == null) {
            return "error:no_installer";
        }

        runOnHostThread(() -> {
            try {
                activity.startActivity(intent);
            } catch (Exception exception) {
                Log.e(TAG, "Unable to start the package installer", exception);
            }
        });
        return "ok";
    }

    @UsedByGodot
    public void openInstallSettings() {
        final Activity activity = getActivity();
        if (activity == null) {
            return;
        }

        Intent intent = new Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES);
        intent.setData(Uri.parse("package:" + activity.getPackageName()));
        if (intent.resolveActivity(activity.getPackageManager()) == null) {
            intent = new Intent(Settings.ACTION_SECURITY_SETTINGS);
        }

        final Intent settingsIntent = intent;
        runOnHostThread(() -> {
            try {
                activity.startActivity(settingsIntent);
            } catch (Exception exception) {
                Log.e(TAG, "Unable to open install settings", exception);
            }
        });
    }

    private static File copyToCache(Activity activity, File source) throws IOException {
        File directory = new File(activity.getCacheDir(), UPDATE_DIR);
        if (!directory.exists() && !directory.mkdirs()) {
            throw new IOException("Unable to create the update cache directory");
        }

        File[] previous = directory.listFiles();
        if (previous != null) {
            for (File file : previous) {
                //noinspection ResultOfMethodCallIgnored
                file.delete();
            }
        }

        String name = source.getName().replaceAll("[^A-Za-z0-9._-]", "_");
        if (!name.toLowerCase(Locale.ROOT).endsWith(".apk")) {
            name += ".apk";
        }

        File target = new File(directory, name);
        try (InputStream input = new FileInputStream(source);
             OutputStream output = new FileOutputStream(target)) {
            byte[] buffer = new byte[64 * 1024];
            int read;
            while ((read = input.read(buffer)) != -1) {
                output.write(buffer, 0, read);
            }
        }

        if (target.length() == 0L) {
            //noinspection ResultOfMethodCallIgnored
            target.delete();
            throw new IOException("The staged APK is empty");
        }
        return target;
    }
}
