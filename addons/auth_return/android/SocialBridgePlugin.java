package com.savethebaby.auth;

import android.app.Activity;
import android.content.Intent;
import org.godotengine.godot.Godot;
import org.godotengine.godot.plugin.GodotPlugin;
import org.godotengine.godot.plugin.UsedByGodot;

/** Native Android share sheet and one-shot friend challenge link handoff. */
public final class SocialBridgePlugin extends GodotPlugin {
    public SocialBridgePlugin(Godot godot) { super(godot); }

    @Override public String getPluginName() { return "SocialBridge"; }

    @UsedByGodot
    public String consumeChallengeLink() {
        Activity activity = getActivity();
        if (activity == null) return "";
        String code = activity.getSharedPreferences("social_links", Activity.MODE_PRIVATE)
                .getString("pending_challenge", "");
        if (!code.isEmpty()) {
            activity.getSharedPreferences("social_links", Activity.MODE_PRIVATE).edit()
                    .remove("pending_challenge").commit();
        }
        return code;
    }

    @UsedByGodot
    public void shareText(String title, String text) {
        Activity activity = getActivity();
        if (activity == null || text == null || text.length() > 2048) return;
        activity.runOnUiThread(() -> {
            Intent send = new Intent(Intent.ACTION_SEND);
            send.setType("text/plain");
            send.putExtra(Intent.EXTRA_SUBJECT, title == null ? "Save The Baby" : title);
            send.putExtra(Intent.EXTRA_TEXT, text);
            activity.startActivity(Intent.createChooser(send, "Share with a friend"));
        });
    }
}
