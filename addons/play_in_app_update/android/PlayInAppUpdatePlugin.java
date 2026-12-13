package com.savethebaby.update;

import android.app.Activity;
import android.app.AlertDialog;
import android.content.IntentSender;
import android.util.Log;

import com.google.android.play.core.install.InstallState;
import com.google.android.play.core.install.InstallStateUpdatedListener;
import com.google.android.play.core.install.model.InstallStatus;
import com.google.android.play.core.install.model.UpdateAvailability;
import com.google.android.play.core.install.model.AppUpdateType;
import com.google.android.play.core.appupdate.AppUpdateInfo;
import com.google.android.play.core.appupdate.AppUpdateManager;
import com.google.android.play.core.appupdate.AppUpdateManagerFactory;

import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

/** Offers a non-blocking Google Play in-app update and prompts to restart when ready. */
public final class PlayInAppUpdatePlugin extends GodotPlugin {
    private static final String TAG = "PlayInAppUpdate";
    private static final int REQUEST_CODE = 7841;
    private AppUpdateManager updateManager;
    private boolean listenerRegistered;

    public PlayInAppUpdatePlugin(Godot godot) {
        super(godot);
    }

    @Override
    public String getPluginName() {
        return "PlayInAppUpdate";
    }

    @UsedByGodot
    public void checkForUpdate() {
        Activity activity = getActivity();
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            updateManager = AppUpdateManagerFactory.create(activity);
            if (!listenerRegistered) {
                updateManager.registerListener(installListener);
                listenerRegistered = true;
            }
            updateManager.getAppUpdateInfo().addOnSuccessListener(info -> {
                if (info.updateAvailability() == UpdateAvailability.UPDATE_AVAILABLE
                        && info.isUpdateTypeAllowed(AppUpdateType.FLEXIBLE)) {
                    startFlexibleUpdate(info, activity);
                } else if (info.updateAvailability() == UpdateAvailability.DEVELOPER_TRIGGERED_UPDATE_IN_PROGRESS) {
                    startFlexibleUpdate(info, activity);
                }
            }).addOnFailureListener(error -> Log.i(TAG, "Update check unavailable", error));
        });
    }

    private void startFlexibleUpdate(AppUpdateInfo info, Activity activity) {
        try {
            updateManager.startUpdateFlowForResult(
                    info, AppUpdateType.FLEXIBLE, activity, REQUEST_CODE);
        } catch (IntentSender.SendIntentException error) {
            Log.w(TAG, "Could not launch Play update prompt", error);
        }
    }

    private final InstallStateUpdatedListener installListener = (InstallState state) -> {
        if (state.installStatus() != InstallStatus.DOWNLOADED) return;
        Activity activity = getActivity();
        if (activity == null) return;
        activity.runOnUiThread(() -> new AlertDialog.Builder(activity)
                .setTitle("Update ready")
                .setMessage("The latest version is ready to install. Restart now?")
                .setPositiveButton("Restart", (dialog, which) -> updateManager.completeUpdate())
                .setNegativeButton("Later", (dialog, which) -> {})
                .setOnCancelListener(dialog -> {})
                .show());
    };
}
