package game.coast.player;

import android.app.*;
import android.content.*;
import android.os.Bundle;
import android.view.View;
import android.webkit.*;
import android.widget.*;
import java.io.*;
import java.nio.charset.StandardCharsets;

public class Player extends Activity {
    private WebView web;
    private File file;
    private void fullscreen() {
        getWindow().getDecorView().setSystemUiVisibility(5894);
    }
    @Override public void onCreate(Bundle state) {
        super.onCreate(state);
        file = new File(getFilesDir(),"coast.html");
        fullscreen();
        if (file.isFile()) play(); else welcome();
    }
    private void welcome() {
        Button open = new Button(this);
        open.setText("Coast Player   •   Open private game (.html)");
        open.setOnClickListener(v -> choose());
        setContentView(open);
    }
    private void choose() {
        Intent i = new Intent(Intent.ACTION_OPEN_DOCUMENT);
        i.addCategory(Intent.CATEGORY_OPENABLE);
        i.setType("*/*");
        startActivityForResult(i,1);
    }
    @Override protected void onActivityResult(int request,int result,Intent data) {
        super.onActivityResult(request,result,data);
        if (request != 1 || result != RESULT_OK || data == null || data.getData() == null) return;
        File temp = new File(getFilesDir(),"pending");
        try (InputStream in = getContentResolver().openInputStream(data.getData())) {
            byte[] all = readFile(in);
            try(FileOutputStream out = new FileOutputStream(temp)){out.write(all);}
            if(!temp.renameTo(file)) throw new IOException();
            play();
        } catch(Exception e) {
            temp.delete();
            Toast.makeText(this,"Select the Coast Drive HTML file.",Toast.LENGTH_LONG).show();
        }
    }
    private byte[] readFile(InputStream in) throws IOException {
        ByteArrayOutputStream out = new ByteArrayOutputStream();
        byte[] buf = new byte[16384];
        int n;
        while((n=in.read(buf))!=-1) {
            if (out.size()+n>12582912) throw new IOException();
            out.write(buf,0,n);
        }
        byte[] bytes=out.toByteArray();
        if (!new String(bytes,0,Math.min(1024,bytes.length),StandardCharsets.UTF_8).contains("Coast Drive</title>")) throw new IOException();
        return bytes;
    }
    private void play() {
        try(InputStream in=new FileInputStream(file)){
            String page=new String(readFile(in),StandardCharsets.UTF_8);
            WebView old=web;
            web=new WebView(this);
            WebSettings s=web.getSettings();
            s.setAllowFileAccess(false);
            s.setAllowContentAccess(false);
            s.setBlockNetworkLoads(true);
            s.setJavaScriptEnabled(true);
            web.setWebViewClient(new WebViewClient(){
                @Override public boolean shouldOverrideUrlLoading(WebView v,WebResourceRequest r){return true;}
            });
            setContentView(web);
            if(old!=null)old.destroy();
            web.loadDataWithBaseURL("https://coast.invalid/",page,"text/html","UTF-8",null);
            fullscreen();
        }catch(IOException e){welcome();}
    }
    @Override public void onBackPressed() {
        if(web==null){finish();return;}
        new AlertDialog.Builder(this).setTitle("Coast Player").setPositiveButton("Resume",null)
            .setNegativeButton("Quit",(d,i)->finish()).setNeutralButton("Replace game",(d,i)->choose()).show();
    }
    @Override public void onWindowFocusChanged(boolean focus){super.onWindowFocusChanged(focus);if(focus)fullscreen();}
    @Override protected void onPause(){if(web!=null)web.onPause();super.onPause();}
    @Override protected void onResume(){super.onResume();if(web!=null)web.onResume();}
}
