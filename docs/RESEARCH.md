# Research notes

This is a cleaned-up version of the project's research log. It covers what was learned about the watch, Samsung's software and Apple's Bluetooth services, plus the papers behind the health algorithms. Each item is marked:

- **Verified**: observed on a real device, or read in the primary source.
- **Unverified**: from secondary sources or memory. Check it before relying on it.

Test device: Galaxy Watch6 Classic LTE (SM-R945F), Wear OS 6 / Android 16 (API 36) / One UI Watch 8, with an iPhone 17.

## Papers

The PDFs are copyrighted and are **not** included. Find them through the DOI or the publisher.

| Reference | Used for |
|---|---|
| Task Force of the European Society of Cardiology and the North American Society of Pacing and Electrophysiology. *Heart rate variability: standards of measurement, physiological interpretation, and clinical use.* Circulation 1996;93(5):1043-1065. doi:[10.1161/01.CIR.93.5.1043](https://doi.org/10.1161/01.CIR.93.5.1043) | HRV definitions (SDNN, RMSSD); 5-minute short-term standard; never compare measures from different recording lengths; ectopic/missing beats bias results, so prefer clean segments and report how many beats were dropped. It also warns that naive filters ("drop intervals >20% off the previous") "behave unsatisfactorily". |
| Shaffer F, Ginsberg JP. *An Overview of Heart Rate Variability Metrics and Norms.* Front Public Health 2017;5:258. doi:[10.3389/fpubh.2017.00258](https://doi.org/10.3389/fpubh.2017.00258) | RMSSD/SDNN/pNN50 formulas; short-term norms (RMSSD about 42 ± 15 ms, SDNN about 50 ± 16 ms); ultra-short windows (10/30/60 s) proposed; missed beats hurt more than extra beats. |
| Clifford GD et al. *AF Classification from a Short Single Lead ECG Recording: the PhysioNet/Computing in Cardiology Challenge 2017.* Computing in Cardiology 2017;44. Dataset: [physionet.org/content/challenge-2017](https://physionet.org/content/challenge-2017/) | Reference for any future rhythm check: 8,528 training recordings at 300 Hz (9-61 s), hidden test set of 3,658; four winners tied at F1 = 0.83; an ensemble reached 0.87; expert labels disagreed a lot. |
| Mukkamala R et al. *Evaluation of the Accuracy of Cuffless Blood Pressure Measurement Devices: Challenges and Proposals.* Hypertension 2021;78(5):1161-1167. doi:[10.1161/HYPERTENSIONAHA.121.17747](https://doi.org/10.1161/HYPERTENSIONAHA.121.17747) | Why cuffless BP validation is hard: the AAMI/ESH/ISO cuff standard is unsuitable for cuffless devices, pooled accuracy can hide zero within-person tracking, and ESH 2021 does not recommend cuffless devices clinically. |
| Liu ZD et al. *Cuffless Blood Pressure Measurement Using Smartwatches: A Large-Scale Validation Study.* IEEE J Biomed Health Inform 2023;27(9):4216- . | Smartwatch ECG + pulse wave + multi-wavelength PPG in 3,077 people. Calibrated best: SBP 2.31 ± 9.57, DBP 1.33 ± 6.43 mmHg. Calibration-free: SBP -0.71 ± 13.04, DBP -0.29 ± 8.78 mmHg. Worse for older and hypertensive people. |
| Aguet C, Van Zaen J, Proença M, Bonnier G, Lemay M (CSEM). *Limitation of Calibration-free PPG-based Blood Pressure Estimation.* 2022. | A single initial calibration cut the error SD by about 33% (SBP) and 47% (DBP); demographics alone did not fix calibration-free models. |
| Caserman P et al. *Assessing the Accuracy of Smartwatch-Based Estimation of Maximum Oxygen Uptake Using the Apple Watch Series 7: Validation Study.* JMIR Biomed Eng 2024;9:e59459. doi:[10.2196/59459](https://doi.org/10.2196/59459) | Wrist VO2 max is rough: MAPE 15.8%, RMSE 8.85 mL/kg/min, ICC 0.47, underestimated (n = 19). |
| Passler S et al. *Validity of Wrist-Worn Activity Trackers for Estimating VO2max and Energy Expenditure.* Int J Environ Res Public Health 2019;16(17):3037. doi:[10.3390/ijerph16173037](https://doi.org/10.3390/ijerph16173037) | MAPE above 10% for all but one of five trackers (n = 24). |
| Heneghan C et al. (Google). Abstract, SLEEP 2024;47(Suppl 1):A130. doi:[10.1093/sleep/zsae067.0302](https://doi.org/10.1093/sleep/zsae067.0302) | State of the art for wrist sleep staging: a ~70-layer CNN on raw green PPG + 3-axis acceleration at 25 Hz, pretrained on MESA and fine-tuned on 184 PSG nights. Wake/sleep accuracy 0.94 (κ 0.79); 4-stage accuracy 0.79 (κ 0.66) vs human scorers at 0.80-0.85. Test set only n = 16, and no code or weights are public. Abstract only. |

**Product rules derived from these papers**

- HRV: report RMSSD/SDNN only for clean 5-minute windows at rest or asleep, and say how many beats were rejected.
- Blood pressure, if ever added: cuff-calibrated **trend only**, with the expected error stated (about ±10 mmHg SBP) and a warning for older and hypertensive users. Never a diagnosis.
- VO2 max, if ever added: a rough trend with a ±15% band.
- Recovery and strain: WHOOP's formulas could not be verified, so any score here has to be the project's own and labelled that way (for example z-scores of HRV, resting heart rate and sleep against a personal baseline).

## Samsung Health Sensor SDK on the watch (verified)

Samsung Health Sensor SDK 1.4.1, Health Platform 1.4.01 on the watch, developer mode on:

- **Developer mode:** in the watch's Health Platform app, tap the title "Health Platform" (not the version label) 10 times within 10 seconds. "[Dev mode]" appears under the title. In this mode the platform skips its per-app policy check for trackers, so your own app can use them without any patching.
- **Supported trackers:** PPG green/red/IR/continuous/on-demand, accelerometer (+continuous), ECG (+on-demand), SpO2 (+on-demand), heart rate (+continuous), BIA (+on-demand), sweat loss, skin temperature (+on-demand/continuous). `EDA_CONTINUOUS` threw `UnsupportedOperationException` on this watch.
- **HEART_RATE_CONTINUOUS:** 1 Hz, heart rate plus a list of beat intervals per sample. The **IBI status was always -1**, so there is no per-beat quality flag and beats have to be cleaned in software. The first sample is a warm-up (hr = 0).
- **ACCELEROMETER(_CONTINUOUS):** 25 Hz integers, about 4096 counts per g (inferred). **Data only arrives if `tracker.flush()` is called** about every 3 s; without it nothing came in 8 s.
- **PPG_CONTINUOUS (G+R+IR):** 25 Hz, needs flush too. Absolute values jumped by large factors mid-recording (LED/gain changes), so normalise per segment.
- **ECG_ON_DEMAND:** about 500 Hz (15,370 points in 30 s), with lead-off detection. The raw waveform has not been analysed yet.
- **SPO2_ON_DEMAND:** about 58 callbacks/s; early samples report "measuring". A final value was not captured in testing.
- **BIA_ON_DEMAND:** no data points in 30 s with a dummy profile. Real profile and finger placement untested. The SDK's BIA output includes Samsung-computed body fat, water, muscle and BMR fields. `TrackerUserProfile` units and gender encoding are undocumented.
- **SKIN_TEMPERATURE_ON_DEMAND** works any time (about 0.2 Hz). **SKIN_TEMPERATURE_CONTINUOUS** delivered nothing in 45 s, possibly sleep-only (unverified).

## Google Wear Health Services on the watch (verified)

- Live measurement: heart rate only.
- Passive: steps, distance, calories, floors, elevation gain, heart rate (daily and incremental).
- Exercise: 82 types, including running, walking, biking, strength training (bench press, squat, deadlift), HIIT, yoga and pool swimming. Running provides heart rate, calories, distance, GPS location, speed, pace, elevation and cadence.
- So workouts, Gym Mode, and all-day heart rate and steps are possible with **standard Google APIs**. HRV/IBI, SpO2, ECG, PPG, skin temperature and BIA need the Samsung SDK.

## Health Connect on the watch: not usable (verified)

- The Jetpack Health Connect client on the watch returned `getSdkStatus = 1` (unavailable), and `getOrCreate` threw `UnsupportedOperationException: SDK version too low or running in a profile`. A Health Connect system service exists on the watch but can't be used by apps.
- Consequence: Samsung Health's **computed** values (sleep stages, VO2 max, BP, stress) can't be read by a third-party watch app. The remaining routes are Samsung's Data SDK on a Samsung phone (not iOS), or computing your own values from raw signals.

## Samsung's "Samsung phone only" health features

Looking at how the Samsung Health Monitor phone app (ECG/BP) decides availability:

- Availability is a **software check on the phone**. It requires a SIM country (MCC) and a Samsung sales-code (CSC) country, both on a supported list (about 58 countries). On a non-Samsung phone the CSC is empty, so the features stay off. It is a region and Samsung-phone check, **not** a hardware or sensor limit.
- The watch sensors work regardless. An independent app that reads the sensors through the official SDK and runs its own algorithms isn't affected by this check. It still needs its own validated algorithms, and for BP, cuff calibration (see the papers above).
- Samsung Health stores far richer data types than it exports through Health Connect, for example heart rate with beat counts, HRV, ECG, blood pressure, SpO2, respiratory rate, skin temperature, sleep and sleep stages, sleep apnea, VO2 max/fitness index, and body composition.

## Apple ANCS and AMS (verified from Apple's specifications and on device)

See [ARCHITECTURE.md](ARCHITECTURE.md#ancs-notes) for UUIDs, byte layouts and behaviour. Key points:

- **A Wear OS watch can be an ANCS client of an iPhone.** Before the device test this was the project's biggest open risk. It works over the same bonded LE link the watch serves its own GATT service on.
- The iPhone exposed these services to the watch: Generic Access/Attribute, Device Information, Battery, Current Time, ANCS, AMS, and a few Apple-private ones.
- ANCS needs "Share System Notifications" turned on for the watch in iOS Bluetooth settings.
- AMS track changes were not pushed reliably, so the watch reads them explicitly.
- No reply capability exists in ANCS (positive/negative actions only).

## Bluetooth capabilities of the watch (verified)

Multiple advertising, LE 2M PHY, coded PHY and extended advertising are all supported, and the advertiser is available. The watch can be a BLE peripheral and an iPhone accessory at the same time.

## Link performance (verified)

- 2 MB test file in 18.3 s (111.7 KB/s); 1 MB resume in 8.5 s (120.2 KB/s); CRC and every byte verified.
- Bug: the watch's GATT server never received `onMtuChanged`, which forced 17-byte chunks. Fix: the iPhone sends its chunk size.
- Estimate: with raw PPG on, about 14 MB per recorded hour, roughly 2 minutes of BLE transfer per hour. Without PPG and with the watch-side motion summary, the files are far smaller.

## Calls (verified)

- Answering via the watch's hands-free connection (`TelecomManager`) moves cellular call audio to the watch. Answering via the ANCS action keeps it on the iPhone.
- VoIP calls (WhatsApp etc.) appear on the hands-free link for only a split second, so their audio can't be routed to the watch.

## Still unverified / open questions

- Google's 2024 sleep-staging paper (only the abstract has been read); "It is All in the Wrist" (κ 0.62, 76.4%) is known only from a search snippet.
- No open-source wrist PPG + accelerometer sleep stager was found.
- Cambridge / UK Biobank wrist VO2 max model, the Uth-Sørensen VO2 max formula, Banister TRIMP, Edwards zones, and the Tanaka HRmax formula (208 - 0.7 × age): all from memory, not verified.
- ECG sampling-rate requirements versus the 300 Hz PhysioNet models, and whether a small on-device model is feasible.
- Whether continuous skin temperature works overnight; SpO2 final values; BIA with a real profile.
- Whether workouts from Samsung's own watch app can be detected from the passive heart rate and motion data recorded by this app.
