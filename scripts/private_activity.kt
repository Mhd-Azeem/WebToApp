package com.webtoapp.template

import android.os.Bundle
import android.webkit.WebView
import android.webkit.WebViewClient
import android.webkit.WebResourceRequest
import android.widget.LinearLayout
import android.widget.Button
import android.widget.TextView
import androidx.appcompat.app.AppCompatActivity
import androidx.webkit.WebViewCompat
import androidx.webkit.WebViewFeature
import androidx.webkit.ProfileStore

/** Separate profile; no normal-tab history, permissions or downloads. */
class PrivateActivity:AppCompatActivity(){
 private var web:WebView?=null
 private var profileName:String?=null
 override fun onCreate(state:Bundle?){
  super.onCreate(state)
  if(!WebViewFeature.isFeatureSupported(WebViewFeature.MULTI_PROFILE)){finish();return}
  val store=ProfileStore.getInstance()
  // Remove abandoned profiles from previous sessions, if the provider permits it.
  store.getAllProfileNames().filter{it.startsWith("wta_private_")}.forEach{runCatching{store.deleteProfile(it)}}
  val name="wta_private_"+java.util.UUID.randomUUID().toString()
  profileName=name
  val view=WebView(this)
  try{WebViewCompat.setProfile(view,name)}catch(e:Exception){view.destroy();finish();return}
  web=view
  view.settings.javaScriptEnabled=true
  view.settings.domStorageEnabled=true
  view.settings.allowFileAccess=false
  view.settings.allowContentAccess=false
  view.settings.cacheMode=android.webkit.WebSettings.LOAD_NO_CACHE
  view.webViewClient=object:WebViewClient(){
   override fun shouldOverrideUrlLoading(view:WebView,request:WebResourceRequest):Boolean=request.url.scheme!="https"
  }
  val layout=LinearLayout(this).apply{orientation=LinearLayout.VERTICAL}
  layout.addView(TextView(this).apply{text="Private session • separate profile; cleanup is best effort"})
  layout.addView(Button(this).apply{text="Close private session";setOnClickListener{finish()}})
  layout.addView(view,LinearLayout.LayoutParams(-1,0,1f));setContentView(layout)
  val home=intent.getStringExtra("home")?:"https://example.com"
  if(home.startsWith("https://"))view.loadUrl(home)
 }
 override fun onDestroy(){
  web?.let{(it.parent as? android.view.ViewGroup)?.removeView(it);it.stopLoading();it.destroy()};web=null
  profileName?.let{runCatching{ProfileStore.getInstance().deleteProfile(it)}}
  super.onDestroy()
 }
}
