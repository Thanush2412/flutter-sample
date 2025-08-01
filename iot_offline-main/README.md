# iot_offline

# 🛠️ Flutter Test App Setup Guide (with `.bat` automation)

This guide walks you through using an automated `.bat` file to quickly scaffold a Flutter test app named `iot_app`, clean it, and prepare it for your own source files (`lib/` folder and `pubspec.yaml`).

---

## 🚀 Step-by-Step Instructions for Version 0.1

### ✅ 1. Run the Setup Script

Use the provided `setup_iot_flutter.bat` file to automate project creation:

file on your system.

### ✅ 2. Copy those folder and .ymal file form the "source" folder to "iot_app" Folder.

### ✅ 3. Run CMD as administrator at the PATH of "iot_app"

### ✅ 4. Run the following Command's:

flutter pub get 

flutter run -d windows        //this is run the app on windows


---

## 🚀 Install on devices as Software:

Windows:

### ✅ 1. Extract the file on the ../APP/Windows.rar

### ✅ 2. Run the iot-Dashboard-V1.exe

Android:

### ✅ 1. Extract the file on the ../APP/Android.rar

### ✅ 2. Install the iot-Dashboard-V1.apk


-------


📱 About This Version
This version of the IoT Dashboard Monitoring App enables users to:

🔍 Scan local Wi-Fi to discover available IoT devices.

📊 Visualize real-time data from each device using dynamic graphs.

📌 View device-specific data by selecting items from the dashboard.

🔄 Manually refresh to retrieve the latest readings from devices.

💡 Monitor all devices in a clean and responsive UI optimized for mobile.

---------

✅ Project Structure Overview:

iot_app/
├── android/
├── ios/
├── lib/              ← Your custom code here
│   └── main.dart
├── pubspec.yaml      ← Your package configuration
├── test/
└── ...

---------

📋 Requirements:

1.Flutter SDK
2.Dart SDK
3.Android Studio or compatible IDE
4.Local Wi-Fi network access for device discovery

