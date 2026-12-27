package com.webtoapp.template

import android.os.Bundle
import android.webkit.WebView
import android.webkit.WebViewClient
import android.webkit.WebResourceRequest
import android.widget.LinearLayout
import android.widget.Button
import androidx.appcompat.app.AppCompatActivity
import androidx.appcompat.app.AlertDialog
import java.io.File

class OfflineActivity:AppCompatActivity(){
 private var web:WebView?=null
 override fun onCreate(state:Bundle?){
  super.onCreate(state)
  val root=LinearLayout(this).apply{orientation=LinearLayout.VERTICAL}
  val button=Button(this).apply{text="Saved offline pages";setOnClickListener{choose()}}
  root.addView(button)
  val view=WebView(this);web=view
  view.settings.javaScriptEnabled=false
  view.settings.allowFileAccess=true
  view.settings.allowContentAccess=false
  view.settings.blockNetworkLoads=true
  view.webViewClient=object:WebViewClient(){
   override fun shouldOverrideUrlLoading(view:WebView,request:WebResourceRequest):Boolean=true
  }
  root.addView(view,LinearLayout.LayoutParams(-1,0,1f));setContentView(root);choose()
 }
 private fun choose(){
  val files=File(filesDir,"offline_pages").listFiles()?.filter{it.extension=="mht"}?.sortedByDescending{it.lastModified()}?:emptyList()
  if(files.isEmpty()){AlertDialog.Builder(this).setMessage("No offline pages saved.").setPositiveButton("OK"){_,_->finish()}.show();return}
  val labels=files.map{java.text.DateFormat.getDateTimeInstance().format(java.util.Date(it.lastModified()))}.toTypedArray()
  AlertDialog.Builder(this).setTitle("Offline pages").setItems(labels){_,i->web?.loadUrl(android.net.Uri.fromFile(files[i]).toString())}.setNeutralButton("Delete all"){_,_->files.forEach{it.delete()};finish()}.setNegativeButton("Close",null).show()
 }
 override fun onDestroy(){web?.destroy();web=null;super.onDestroy()}
}
