plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.padelup.subflip"
    // 37 au moins : les notifications locales (les rappels de paiement) le demandent.
    compileSdk = maxOf(flutter.compileSdkVersion, 37)
    ndkVersion = flutter.ndkVersion

    compileOptions {
        // Les rappels planifiés se servent des dates de Java, à apporter aux anciens Android.
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.padelup.subflip"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        multiDexEnabled = true
    }

    // La clé d'envoi de Google Play arrive par l'environnement (workflow GitHub), alias « upload ».
    // Sans elle, la version release est signée avec la clé de débogage : elle s'installe, mais ne se publie pas.
    val uploadKeystore = System.getenv("SUBFLIP_KEYSTORE")
    val uploadPassword = System.getenv("SUBFLIP_KEYSTORE_PASSWORD")
    val hasUploadKey = !uploadKeystore.isNullOrEmpty() && !uploadPassword.isNullOrEmpty()

    signingConfigs {
        if (hasUploadKey) {
            create("upload") {
                storeFile = file(uploadKeystore!!)
                storePassword = uploadPassword
                keyAlias = "upload"
                keyPassword = uploadPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (hasUploadKey) "upload" else "debug")
        }
    }

    // Le widget de l'écran d'accueil montre les tuiles des services : leurs images sont dans widget_assets,
    // le même dossier que pour le widget de l'iPhone.
    sourceSets {
        getByName("main") {
            assets.srcDir("../../widget_assets")
        }
    }

    // Les tests du widget le dessinent pour de bon, avec ses mises en page et ses images.
    testOptions {
        unitTests {
            isIncludeAndroidResources = true
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.18.1")
}
