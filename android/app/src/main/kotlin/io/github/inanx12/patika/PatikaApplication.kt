package io.github.inanx12.patika

import android.app.Application
import android.util.Log
import androidx.work.Configuration

/**
 * WorkManager'ı uygulama açılışında DEĞİL, ilk ihtiyaç duyulduğunda başlatır
 * ("on-demand initialization"). Böylece uygulamanın açılması WorkManager'a ve
 * onun veritabanına hiç bağlı olmaz; WorkManager yalnızca yürüyüş algılama
 * bir kontrol planladığında devreye girer.
 */
class PatikaApplication : Application(), Configuration.Provider {
    override val workManagerConfiguration: Configuration
        get() = Configuration.Builder()
            .setMinimumLoggingLevel(Log.WARN)
            .build()
}
