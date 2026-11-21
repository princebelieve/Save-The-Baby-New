package com.savethebaby.review;

import android.app.Activity;
import android.content.ActivityNotFoundException;
import android.content.Intent;
import android.net.Uri;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;
import com.google.android.play.core.review.ReviewInfo;
import com.google.android.play.core.review.ReviewManager;
import com.google.android.play.core.review.ReviewManagerFactory;

/** Opens the Play-managed review flow without collecting or rewarding ratings. */
public final class PlayReviewPlugin extends GodotPlugin {
    public PlayReviewPlugin(Godot godot) { super(godot); }

    @Override public String getPluginName() { return "PlayReview"; }

    @UsedByGodot
    public void requestReview() {
        Activity activity = getActivity();
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            ReviewManager manager = ReviewManagerFactory.create(activity);
            manager.requestReviewFlow().addOnCompleteListener(request -> {
                if (!request.isSuccessful()) return;
                ReviewInfo reviewInfo = request.getResult();
                manager.launchReviewFlow(activity, reviewInfo).addOnCompleteListener(flow -> {
                    // Play does not report whether a review was shown or submitted.
                });
            });
        });
    }

    @UsedByGodot
    public void openStoreListing() {
        Activity activity = getActivity();
        if (activity == null) return;
        activity.runOnUiThread(() -> {
            String packageName = activity.getPackageName();
            Intent market = new Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=" + packageName));
            market.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
            try {
                activity.startActivity(market);
            } catch (ActivityNotFoundException exception) {
                Intent web = new Intent(Intent.ACTION_VIEW,
                        Uri.parse("https://play.google.com/store/apps/details?id=" + packageName));
                web.addFlags(Intent.FLAG_ACTIVITY_NEW_TASK);
                activity.startActivity(web);
            }
        });
    }
}
