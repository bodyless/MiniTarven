package com.minitarven.mini_tarven

import android.view.ViewGroup
import androidx.lifecycle.Lifecycle
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.android.FlutterTextureView
import io.flutter.embedding.android.RenderMode

class MainActivity : FlutterActivity() {
    // 有的系统在 onResume 之后才把表面收掉。立刻挂一次，稍后再挂一次。
    private val resumeRemountDelayMs = 300L

    private var textureView: FlutterTextureView? = null
    private var leftForeground = false
    private var remount: Runnable? = null

    // HyperOS 切到后台会销毁 TextureView。只换 RenderMode 不够：
    // onSurfaceTextureDestroyed 返回 true 后，系统经常不再回调 available。
    // 窗口底色是近黑的，表面空着就是一片黑，直到进程重建这块 View。
    override fun getRenderMode(): RenderMode = RenderMode.texture

    override fun onFlutterTextureViewCreated(flutterTextureView: FlutterTextureView) {
        textureView = flutterTextureView
    }

    override fun onPause() {
        cancelRemount()
        super.onPause()
        leftForeground = true
    }

    override fun onResume() {
        super.onResume()
        if (!leftForeground) return
        leftForeground = false
        val view = textureView ?: return
        val decor = window.decorView
        val task = Runnable { remountTexture(view) }
        remount = task
        decor.post(task)
        decor.postDelayed(task, resumeRemountDelayMs)
    }

    override fun onDestroy() {
        cancelRemount()
        textureView = null
        super.onDestroy()
    }

    private fun cancelRemount() {
        val task = remount ?: return
        window.decorView.removeCallbacks(task)
        remount = null
    }

    // 摘下再挂上，迫使系统发一块新表面。此时 Activity 已 resume，
    // available 会走完整的 onSurfaceCreated，而不是停在失效的纹理上。
    // 不要在 removeView 之后用这块 View 自己的 post 去 addView：摘掉之后它的消息不会跑。
    private fun remountTexture(view: FlutterTextureView) {
        if (isFinishing || view !== textureView) return
        if (!lifecycle.currentState.isAtLeast(Lifecycle.State.RESUMED)) return
        val parent = view.parent as? ViewGroup ?: return
        val index = parent.indexOfChild(view)
        if (index < 0) return
        val params = view.layoutParams
        parent.removeView(view)
        parent.addView(view, index, params)
    }
}
