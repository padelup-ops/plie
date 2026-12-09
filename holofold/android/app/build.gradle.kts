plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.android")
}

android {
    namespace = "com.padelup.foldholo"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.padelup.foldholo"
        // Android 11 : c'est là qu'apparaît le capteur d'angle de charnière (Sensor.TYPE_HINGE_ANGLE).
        minSdk = 30
        targetSdk = 36
        // Google Play exige un numéro plus grand à chaque envoi : la CI le donne, 1 en local.
        versionCode = System.getenv("FOLDHOLO_VERSION_CODE")?.toInt() ?: 1
        versionName = "1.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }

    // La clé d'envoi Google Play n'est jamais dans le dépôt : la CI la reçoit de ses secrets.
    val uploadKey = System.getenv("FOLDHOLO_UPLOAD_KEYSTORE")?.let(::file)?.takeIf { it.exists() }
    signingConfigs {
        if (uploadKey != null) {
            create("upload") {
                storeFile = uploadKey
                storePassword = System.getenv("FOLDHOLO_UPLOAD_PASSWORD")
                keyAlias = "upload"
                keyPassword = System.getenv("FOLDHOLO_UPLOAD_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            if (uploadKey != null) signingConfig = signingConfigs.getByName("upload")
        }
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    // Les cartes des astres, les sons et les dinosaures sont ceux de l'app iOS : on les lit là où ils sont, sans copie.
    sourceSets["main"].assets.srcDirs(
        "src/main/assets",
        "../../Holofold/Astres",
        "../../Holofold/Sons",
        "../../Holofold/Dinos",
    )

    androidResources {
        // Les sons et les modèles sont lus tels quels : on ne les compresse pas dans l'APK.
        noCompress += listOf("m4a", "dino")
    }
}

kotlin {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

dependencies {
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.activity:activity-ktx:1.11.0")
    implementation("androidx.lifecycle:lifecycle-runtime-ktx:2.9.4")
    implementation("androidx.window:window:1.5.1")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("androidx.camera:camera-core:1.5.3")
    implementation("androidx.camera:camera-camera2:1.5.3")
    implementation("androidx.camera:camera-lifecycle:1.5.3")
    // Le modèle de détection est livré dans l'APK : rien n'est téléchargé au premier lancement.
    implementation("com.google.mlkit:face-detection:16.1.7")

    testImplementation("junit:junit:4.13.2")
}
