package com.savethebaby.auth;

import android.app.Activity;
import android.content.Intent;
import android.net.Uri;
import android.os.Bundle;
import java.util.regex.Pattern;

/** Forwards sign-in and friend challenge links to the existing game task. */
public final class AuthReturnActivity extends Activity {
    private static final Pattern CHALLENGE = Pattern.compile("/[A-Za-z0-9_-]{43}");

    @Override public void onCreate(Bundle savedInstanceState) {
        super.onCreate(savedInstanceState);
        Uri uri = getIntent().getData();
        if (uri != null && "savethebaby".equals(uri.getScheme())) {
            boolean auth = "auth".equals(uri.getHost()) && "/complete".equals(uri.getPath());
            boolean challenge = "challenge".equals(uri.getHost()) && CHALLENGE.matcher(uri.getPath() == null ? "" : uri.getPath()).matches();
            if (challenge) {
                String code = uri.getPath().substring(1);
                getSharedPreferences("social_links", MODE_PRIVATE).edit().putString("pending_challenge", code).apply();
            }
            if (auth || challenge) {
                Intent game = new Intent(Intent.ACTION_VIEW, uri);
                game.setClassName(getPackageName(), "com.godotengine.godot.GodotApp");
                game.addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP | Intent.FLAG_ACTIVITY_SINGLE_TOP);
                startActivity(game);
            }
        }
        finish();
    }
}
