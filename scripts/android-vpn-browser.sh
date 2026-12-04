set -euo pipefail
sdk="${ANDROID_HOME:?}"
tools=$(find "$sdk/build-tools" -name d8 | sort -V | tail -1)
tools=${tools%/d8}
api=$(find "$sdk/platforms" -name android.jar | sort -V | tail -1)
qa=$(mktemp -d)
cat > "$qa/AndroidManifest.xml" <<'XML'
<manifest xmlns:android="http://schemas.android.com/apk/res/android"
    package="io.github.circuitwizard_si.relaydeck.testbrowser">
    <uses-sdk android:minSdkVersion="23" android:targetSdkVersion="33"/>
    <uses-permission android:name="android.permission.INTERNET"/>
    <application android:label="RelayDeck QA Browser" android:usesCleartextTraffic="true">
        <activity android:name=".Browser" android:exported="true"/>
    </application>
</manifest>
XML
cat > "$qa/Browser.java" <<'JAVA'
package io.github.circuitwizard_si.relaydeck.testbrowser;
import android.app.Activity;
import android.os.Bundle;
import android.util.Log;
import android.webkit.WebView;
import android.webkit.WebViewClient;
public class Browser extends Activity {
    @Override protected void onCreate(Bundle state) {
        super.onCreate(state);
        WebView browser = new WebView(this);
        browser.setWebViewClient(new WebViewClient() {
            @Override public void onPageFinished(WebView view, String url) {
                Log.i("RelayDeckQABrowser", String.valueOf(view.getTitle()));
            }
        });
        setContentView(browser);
        browser.loadUrl(getIntent().getDataString());
    }
}
JAVA
mkdir -p "$qa/classes"
javac --release 8 -classpath "$api" -d "$qa/classes" "$qa/Browser.java"
"$tools/d8" --release --min-api 23 --lib "$api" --output "$qa" $(find "$qa/classes" -name '*.class')
"$tools/aapt2" link -o "$qa/unsigned.apk" --manifest "$qa/AndroidManifest.xml" -I "$api"
(cd "$qa" && zip -q unsigned.apk classes.dex)
"$tools/zipalign" -p 4 "$qa/unsigned.apk" "$qa/aligned.apk"
keytool -genkeypair -keystore "$qa/test.jks" -storepass android -keypass android -alias qa -keyalg RSA -dname 'CN=RelayDeck QA' -validity 1
"$tools/apksigner" sign --ks "$qa/test.jks" --ks-pass pass:android --out "$qa/browser.apk" "$qa/aligned.apk"
adb install "$qa/browser.apk"
