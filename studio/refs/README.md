# Moon Studio 参考图库（`studio/refs/`）

按 Studio 第一性原理管线分层归档，共 **110 张**（全部目视质检、去重、无水印）：
**`01_skeleton`（L1 骨骼与年龄比例）→ `02_muscles`（L2 肌群与肌腱）→ `03_fat_body_types`（L3 脂肪垫与体型谱系）→ `04_veins_skin`（L4 表浅静脉与老化皮肤）→ `05_surface_realistic`（L5 写实体表）→ `06_surface_anime`（L5/L6 二次元素体与简化解剖）→ `07_character_style`（L7 写实 vs 二次元成品标杆）**。

## 维度覆盖速查

| 维度 | 覆盖范围 | 对应目录 |
| --- | --- | --- |
| **性别** | 男 / 女 / 男女同框对照（骨骼、颅骨、骨盆 Q 角、肌肉、脂肪垫、素体、成品） | `01_skeleton/` `02_muscles/` `03_fat_body_types/` `05–07` |
| **年龄** | 1 岁幼童 → 儿童 → 少年 → 青年 → 中壮年 → 老年（头身比、骨肌退化、皮肤松弛与皱纹） | `01_skeleton/age_proportions/` `04_veins_skin/skin_aging/` `05–07` |
| **肌肉量** | 精瘦 / 匀称 / 运动健美 / 重度肌量（写实与二次元肌肉体块对照） | `02_muscles/` `03_fat_body_types/body_spectrum/` `05_surface_realistic/` `07_character_style/` |
| **脂肪量** | 男 8%–35% / 女 15%–45% 体脂率、男女全身皮下脂肪垫、头颈 16 组与面部脂肪分布 | `03_fat_body_types/` |
| **风格（重点）** | **写实风格**（解剖、表皮素体、毛孔/SSS/皱纹 PBR 渲染）与 **二次元风格**（素体拓扑、简化解剖块面、头脸/手足/发束、3渲2 全体型成品） | `05_surface_realistic/` `06_surface_anime/` `07_character_style/` |

---

## 1. `01_skeleton/` — L1 骨骼、跨骨装配与全年龄比例（35 张）

| 子目录 | 文件 | 校准重点 |
| --- | --- | --- |
| `full_body/` | [skeleton_full_body_4views_3d_study.jpg](01_skeleton/full_body/skeleton_full_body_4views_3d_study.jpg) | 全身 3D 骨骼正/侧/背四视图：头肩比、肋笼宽与肩宽、侧面铅垂线与手脚长度 |
| `full_body/` | [skeleton_full_body_5views_dark.jpg](01_skeleton/full_body/skeleton_full_body_5views_dark.jpg) | 5 视角简化体块骨骼（头-胸-骨盆三大体块倾角与肩带关系） |
| `full_body/` | [skeleton_full_body_5views_light.jpg](01_skeleton/full_body/skeleton_full_body_5views_light.jpg) | 5 视角白底写实 3D 全身骨骼三视图（含正/3/4/侧/后斜/背） |
| `full_body/` | [skeleton_7section_proportion_grid.jpg](01_skeleton/full_body/skeleton_7section_proportion_grid.jpg) | 7 头身全身骨骼标准网格 + 颅颈侧面方框 + 锁骨斜度 + 骨盆/手/膝比例 |
| `full_body/` | [skeleton_head_unit_proportions_chart.jpg](01_skeleton/full_body/skeleton_head_unit_proportions_chart.jpg) | 1 HU 头身单位量化外框图（颅 1×0.7 HU、胸廓 1.5 HU 后倾、骨盆 1×1.2 HU 前倾） |
| `full_body/` | [skeleton_male_female_lateral_planes.jpg](01_skeleton/full_body/skeleton_male_female_lateral_planes.jpg) | 男女全身侧面骨骼-体表对比 + 三大体块侧面倾斜面 |
| `full_body/` | [skeleton_female_transparent_body_3views.jpg](01_skeleton/full_body/skeleton_female_transparent_body_3views.jpg) | 二次元女性半透明体表叠加内部骨骼（侧/正/3/4：头颈肩胸盆在风格化体内的位置） |
| `full_body/` | [skeleton_3layer_ecorche_progression.jpg](01_skeleton/full_body/skeleton_3layer_ecorche_progression.jpg) | Grassetti 三层解剖演进（浅肌 → 深肌 → 完整骨骼肩带与胸廓贴合） |
| `full_body/` | [skeleton_half_ecorche_3d_sculpt.jpg](01_skeleton/full_body/skeleton_half_ecorche_3d_sculpt.jpg) | 经典半骨半肌 3D 雕塑正面对照（锁骨/肱骨头与三角肌/胸肌关系） |
| `shoulder_thorax/` | [skull_cervical_clavicle_scapula_ribcage_3views.jpg](01_skeleton/shoulder_thorax/skull_cervical_clavicle_scapula_ribcage_3views.jpg) | 颅骨+颈椎+肩胛+锁骨+胸廓+骨盆三视角（背/后侧/前侧 3/4，C1 贴颅底与肩胛 30° 贴肋） |
| `shoulder_thorax/` | [cervical_scapula_clavicle_ribcage_lateral.jpg](01_skeleton/shoulder_thorax/cervical_scapula_clavicle_ribcage_lateral.jpg) | 纯侧面颈椎-锁骨-肩胛-胸廓-腰椎-骨盆（第 1 肋斜降、盂窝贴肋、脊柱 S 曲与骨盆前倾） |
| `shoulder_thorax/` | [cervical_clavicle_scapula_ribcage_front_3q.jpg](01_skeleton/shoulder_thorax/cervical_clavicle_scapula_ribcage_front_3q.jpg) | 前 3/4 颈椎-锁骨 S 弯-胸骨柄-肋弓-骨盆（锁骨无缝入切迹、上胸饱满卵筒与骶髂锁合） |
| `shoulder_thorax/` | [skull_spine_ribcage_pelvis_front_back_3q.jpg](01_skeleton/shoulder_thorax/skull_spine_ribcage_pelvis_front_back_3q.jpg) | 颅骨+全脊柱+胸廓+骨盆正后 3/4 雕塑对照（胸椎后凸、肋软骨弓与骶髂背侧咬合） |
| `spine_pelvis/` | [pelvis_sacrum_4views_3d_cgatlas.jpg](01_skeleton/spine_pelvis/pelvis_sacrum_4views_3d_cgatlas.jpg) | CGATLAS 骨盆与骶骨正/背/顶/底四视图（零缝隙骶髂关节楔形锁合） |
| `spine_pelvis/` | [pelvis_lumbar_sacrum_11views.jpg](01_skeleton/spine_pelvis/pelvis_lumbar_sacrum_11views.jpg) | 腰椎+骶骨+骨盆+股骨近端 11 视角全向关节装配 |
| `spine_pelvis/` | [lumbar_sacrum_pelvis_front_3q_3d.jpg](01_skeleton/spine_pelvis/lumbar_sacrum_pelvis_front_3q_3d.jpg) | 腰椎-椎间盘-骶骨-髂骨前 3/4 清晰 3D 衔接 |
| `spine_pelvis/` | [pelvis_sacrum_femur_hip_joint_3d.jpg](01_skeleton/spine_pelvis/pelvis_sacrum_femur_hip_joint_3d.jpg) | 髋骨+骶髂关节+髋臼+股骨头/颈/大小转子标注图 |
| `spine_pelvis/` | [hip_joint_ligaments_pelvis_femur_atlas.jpg](01_skeleton/spine_pelvis/hip_joint_ligaments_pelvis_femur_atlas.jpg) | 髋关节与骶髂韧带解剖图谱（月状面、股骨颈囊与大/小转子） |
| `joints/` | [arm_scapula_humerus_elbow_hand_3views_zbrush.jpg](01_skeleton/joints/arm_scapula_humerus_elbow_hand_3views_zbrush.jpg) | ZBrush 上肢全骨三视图（肩胛-肱骨-肘关节-尺桡骨-手骨装配） |
| `joints/` | [elbow_forearm_pronation_supination_hand_3d.jpg](01_skeleton/joints/elbow_forearm_pronation_supination_hand_3d.jpg) | 肘关节、尺桡骨旋后/旋前交叉与腕掌指骨详图 |
| `joints/` | [lower_limb_pelvis_knee_foot_anterior_3d.jpg](01_skeleton/joints/lower_limb_pelvis_knee_foot_anterior_3d.jpg) | 下肢骨骼正/背两视角（骨盆-股骨 Q 角-膝-胫腓-足装配） |
| `joints/` | [lower_limb_pelvis_knee_foot_front_lat3q.jpg](01_skeleton/joints/lower_limb_pelvis_knee_foot_front_lat3q.jpg) | 骨盆+双下肢正面 3D 雕塑（骶髂、股骨斜角、髌骨与踝穴） |
| `joints/` | [tibia_fibula_knee_ankle_malleoli_cgatlas.jpg](01_skeleton/joints/tibia_fibula_knee_ankle_malleoli_cgatlas.jpg) | CGATLAS 胫腓骨正/背高清 3D 雕塑（胫骨平台、腓骨头与不对称内外踝） |
| `sex_pelvis_body/` | [pelvis_femur_angle_male_female.png](01_skeleton/sex_pelvis_body/pelvis_femur_angle_male_female.png) | 男女骨盆宽窄、坐骨结节距、耻骨弓高度与股骨斜角对照 |
| `sex_pelvis_body/` | [pelvis_subpubic_angle_90_vs_120.jpg](01_skeleton/sex_pelvis_body/pelvis_subpubic_angle_90_vs_120.jpg) | 3D 骨盆耻骨下角对比（男 ~90° vs 女 ~120°） |
| `sex_pelvis_body/` | [skeleton_full_body_male_female_differences.jpg](01_skeleton/sex_pelvis_body/skeleton_full_body_male_female_differences.jpg) | 男女全身骨骼差异：胸廓、髂骨翼外展、重心位置与 Q 角 |
| `skull/` | [skull_male_female_4views_details.jpg](01_skeleton/skull/skull_male_female_4views_details.jpg) | 男女颅骨四视角 + 眉弓/眼眶/下颌角/牙弓特写对比 |
| `skull/` | [skull_male_female_landmark_notes.jpg](01_skeleton/skull/skull_male_female_landmark_notes.jpg) | 男女颅骨骨标分区色块与角度注释（前额、颞线、下颌角） |
| `skull/` | [skull_4stage_planar_sculpt_progression.jpg](01_skeleton/skull/skull_4stage_planar_sculpt_progression.jpg) | 颅骨四阶段从大块面到精细解剖的 3D 雕刻演进（正/侧/3/4） |
| `hand_foot/` | [hand_bones_dorsal_3d_sculpt.jpg](01_skeleton/hand_foot/hand_bones_dorsal_3d_sculpt.jpg) | 手背腕骨、掌骨与指骨 3D 实体骨骼比例 |
| `hand_foot/` | [hand_bones_labeled_diagram.jpg](01_skeleton/hand_foot/hand_bones_labeled_diagram.jpg) | 手骨与尺桡骨茎突全名标注图 |
| `hand_foot/` | [foot_ankle_bones_3d_render.jpg](01_skeleton/hand_foot/foot_ankle_bones_3d_render.jpg) | 足踝骨骼 3D 渲染（踝穴、跗骨、跖骨与趾骨比例） |
| `age_proportions/` | [proportions_adult_teen_child_head_ratios.jpg](01_skeleton/age_proportions/proportions_adult_teen_child_head_ratios.jpg) | 成人 / 少年 / 儿童头身比与腿长占比变化 |
| `age_proportions/` | [proportions_child_preteen_adult_face_aging.jpg](01_skeleton/age_proportions/proportions_child_preteen_adult_face_aging.jpg) | 4.5 / 6 / 8 头身成长比例 + 头脸随年龄纵向拉长对比 |
| `age_proportions/` | [proportions_growth_1yr_to_adult_chart.jpg](01_skeleton/age_proportions/proportions_growth_1yr_to_adult_chart.jpg) | 1 岁至成人多阶段身高、躯干与四肢比例演进表 |

## 2. `02_muscles/` — L2 骨骼肌与肌腱解剖（20 张）

| 子目录 | 文件 | 校准重点 |
| --- | --- | --- |
| `full_body/` | [ecorche_male_front_muscle_skeleton_4k.jpg](02_muscles/full_body/ecorche_male_front_muscle_skeleton_4k.jpg) | 4K 男性全身正面左肌右骨 3D 肌肉解剖对照 |
| `full_body/` | [ecorche_male_back_deep_superficial.jpg](02_muscles/full_body/ecorche_male_back_deep_superficial.jpg) | 全身背面深浅两层对照（左深层 / 右浅层） |
| `full_body/` | [ecorche_female_front_back_side.jpg](02_muscles/full_body/ecorche_female_front_back_side.jpg) | 女性全身正/背/侧三视图 3D 肌肉解剖 |
| `full_body/` | [ecorche_female_vs_male_half_skin_clay.jpg](02_muscles/full_body/ecorche_female_vs_male_half_skin_clay.jpg) | 男女同框半皮半肌泥塑对比（性别肌量与轮廓差异） |
| `head_neck/` | [head_neck_planes_muscles_skull_multiview.jpg](02_muscles/head_neck/head_neck_planes_muscles_skull_multiview.jpg) | 头颈多视角 3D 雕刻：体表块面、面部表情肌/胸锁乳突肌与颅骨对照 |
| `head_neck/` | [face_neck_muscles_3q_labeled_diagram.jpg](02_muscles/head_neck/face_neck_muscles_3q_labeled_diagram.jpg) | 3/4 视角面部表情肌与颈肌编号标注图 |
| `head_neck/` | [face_muscles_front_colorcoded_3d.jpg](02_muscles/head_neck/face_muscles_front_colorcoded_3d.jpg) | 正面 3D 分色面部表情肌分布（额肌、眼轮匝肌、颧肌、咬肌、颏肌） |
| `torso_front/` | [torso_front_side_surface_vs_colorcoded.png](02_muscles/torso_front/torso_front_side_surface_vs_colorcoded.png) | 躯干侧/3/4/正面体表光影与胸大肌/前锯肌/腹肌分色对照 |
| `torso_front/` | [torso_high_muscularity_clay_front_side.jpg](02_muscles/torso_front/torso_high_muscularity_clay_front_side.jpg) | 高肌肉量男性正/侧面泥塑：胸肌、前锯肌指状交错、腹直肌与腹外斜肌 |
| `torso_front/` | [torso_full_front_colorcoded_muscle_groups.jpg](02_muscles/torso_front/torso_full_front_colorcoded_muscle_groups.jpg) | 全身正面分色肌群边界对照（胸、三角肌、腹斜肌、股四头与缝匠肌） |
| `torso_back/` | [back_trapezius_latissimus_realism.jpg](02_muscles/torso_back/back_trapezius_latissimus_realism.jpg) | 高写实风筝斜方肌、C7 菱形腱膜、背阔肌-胸腰筋膜与臀肌过渡 |
| `torso_back/` | [back_dynamic_abduction.png](02_muscles/torso_back/back_dynamic_abduction.png) | 抬臂动态背部肌群挤压与连续肌纤维流向 |
| `torso_back/` | [scapula_rotator_cuff_closeup.jpg](02_muscles/torso_back/scapula_rotator_cuff_closeup.jpg) | 肩胛骨背面冈上/冈下/小圆/大圆肌填窝形态与肌外膜反光 |
| `arm_hand/` | [arm_forearm_6views.jpg](02_muscles/arm_hand/arm_forearm_6views.jpg) | 上肢六视角：多羽三角肌、肱二/肱肌/肱三马蹄腱、前臂肌腹与细腕腱 |
| `arm_hand/` | [hand_dorsal_extensor_tendons_retinaculum_3d.jpg](02_muscles/arm_hand/hand_dorsal_extensor_tendons_retinaculum_3d.jpg) | 手背伸肌腱、伸肌支持带、骨间肌与尺桡骨远端 3D 渲染 |
| `arm_hand/` | [forearm_hand_extensors_colorcoded_labeled.jpg](02_muscles/arm_hand/forearm_hand_extensors_colorcoded_labeled.jpg) | 前臂与手背伸肌群分色标注（肌腹转扁腱走势） |
| `arm_hand/` | [hand_palmar_thenar_flexor_tendons_illustration.jpg](02_muscles/arm_hand/hand_palmar_thenar_flexor_tendons_illustration.jpg) | 掌面鱼际肌、屈肌支持带与指浅/深屈肌腱分层解剖 |
| `leg_foot/` | [leg_itband_sartorius_lat_med.jpg](02_muscles/leg_foot/leg_itband_sartorius_lat_med.jpg) | 下肢外/内侧：宽幅珠光髂胫束、缝匠肌丝带、股四头/内收肌与膝前层次 |
| `leg_foot/` | [calf_foot_lateral_profile.jpg](02_muscles/leg_foot/calf_foot_lateral_profile.jpg) | 小腿与足部侧面标注：跟腱前凹弧度与跟骨/跗骨/跖骨侧面轮廓 |
| `leg_foot/` | [ankle_foot_retinacula_tendons.png](02_muscles/leg_foot/ankle_foot_retinacula_tendons.png) | 足踝特写：上下伸肌支持带、内外踝韧带扇面与足背肌腱走向 |

## 3. `03_fat_body_types/` — L3 脂肪垫与体型谱系（9 张）

| 子目录 | 文件 | 校准重点 |
| --- | --- | --- |
| `fat_pads/` | [fat_pads_male_subcutaneous_body_chart.jpg](03_fat_body_types/fat_pads/fat_pads_male_subcutaneous_body_chart.jpg) | 男性皮下脂肪垫正/背/侧面分布与臀沟脂肪韧带折痕 |
| `fat_pads/` | [fat_pads_female_anatomy_front_back.jpg](03_fat_body_types/fat_pads/fat_pads_female_anatomy_front_back.jpg) | 女性皮下脂肪垫叠加肌肉正背面分布（胸、侧腰、臀、内外大腿、鹅足与跟腱前） |
| `fat_pads/` | [fat_pads_female_goldfinger_plate.png](03_fat_body_types/fat_pads/fat_pads_female_goldfinger_plate.png) | Eliot Goldfinger 经典女性皮下脂肪垫正/背/侧三视图解剖图版 |
| `fat_pads/` | [fat_pads_female_mammary_cooper_ligaments.jpg](03_fat_body_types/fat_pads/fat_pads_female_mammary_cooper_ligaments.jpg) | 女性乳房脂肪小叶与 Cooper 悬韧带在胸廓上的 3D 结构 |
| `fat_pads/` | [fat_pads_head_neck_16_compartments.jpg](03_fat_body_types/fat_pads/fat_pads_head_neck_16_compartments.jpg) | 头颈 16 组浅层脂肪垫编号与由瘦到胖的体表变化对照 |
| `fat_pads/` | [fat_pads_facial_deposits_thin_vs_thick.jpg](03_fat_body_types/fat_pads/fat_pads_facial_deposits_thin_vs_thick.jpg) | 面部脂肪厚度热力图：消瘦 vs 丰满面颊/下颌脂肪堆积规律 |
| `body_spectrum/` | [body_types_7stage_lean_to_obese_male_female.png](03_fat_body_types/body_spectrum/body_types_7stage_lean_to_obese_male_female.png) | 男女七档体型连续谱系（极瘦 → 苗条 → 运动 → 肌肉 → 标准 → 微胖 → 肥胖） |
| `body_spectrum/` | [body_fat_pct_women_15_45_men_8_35_chart.jpg](03_fat_body_types/body_spectrum/body_fat_pct_women_15_45_men_8_35_chart.jpg) | 女性 15%–45% 与男性 8%–35% 体脂率视觉对照及年龄段参考表 |
| `body_spectrum/` | [body_heavy_muscular_high_fat_male_turnaround.png](03_fat_body_types/body_spectrum/body_heavy_muscular_high_fat_male_turnaround.png) | 高肌量 + 偏高体脂重装壮汉 3D 多视角（厚脂肪层下的大块肌肉体态） |

## 4. `04_veins_skin/` — L4 表浅静脉网与写实皮肤老化（8 张）

| 子目录 | 文件 | 校准重点 |
| --- | --- | --- |
| `veins/` | [veins_full_body_systemic_superficial_map.jpg](04_veins_skin/veins/veins_full_body_systemic_superficial_map.jpg) | 全身浅/深静脉系统图（颈外、头/贵要、大/小隐静脉与手足背静脉弓） |
| `veins/` | [veins_arm_forearm_hand_superficial_deep.jpg](04_veins_skin/veins/veins_arm_forearm_hand_superficial_deep.jpg) | 上臂、前臂与手部浅/深静脉路径详图 |
| `veins/` | [veins_tendons_hand_anatomy_skin_clay.png](04_veins_skin/veins/veins_tendons_hand_anatomy_skin_clay.png) | 手背肌腱与表浅静脉三联对照：解剖路径、表皮蓝绿色差、泥塑凸起高度 |
| `veins/` | [veins_leg_saphenous_4views_dissection_3d.jpg](04_veins_skin/veins/veins_leg_saphenous_4views_dissection_3d.jpg) | 2K 下肢四视角 3D 表浅剥皮雕刻：大/小隐静脉绕行小腿肌腹与足背 |
| `skin_aging/` | [aging_elderly_head_wrinkles_jowls_3views_sculpt.jpg](04_veins_skin/skin_aging/aging_elderly_head_wrinkles_jowls_3views_sculpt.jpg) | 2K 老年男性 3D 头雕三视图：额纹、鱼尾纹、法令纹、下颌赘肉与颈阔肌索带 |
| `skin_aging/` | [aging_elderly_male_bust_scott_eaton_sculpt.jpg](04_veins_skin/skin_aging/aging_elderly_male_bust_scott_eaton_sculpt.jpg) | Scott Eaton 老年男性胸像雕刻：重力下垂脂肪垫、眼袋与松弛皮肤褶皱 |
| `skin_aging/` | [skin_wrinkles_pores_zbrush_detail_sculpt.png](04_veins_skin/skin_aging/skin_wrinkles_pores_zbrush_detail_sculpt.png) | ZBrush 皮肤皱纹方向、毛孔高频法线微细节雕刻参考 |
| `skin_aging/` | [skin_aged_face_pores_lip_creases_closeup.jpg](04_veins_skin/skin_aging/skin_aged_face_pores_lip_creases_closeup.jpg) | 老年面部口周放射状细纹、毛孔、法令纹与皮肤次表面散射特写 |

## 5. `05_surface_realistic/` — L5 写实体表素体与手足（9 张）

| 子目录 | 文件 | 校准重点 |
| --- | --- | --- |
| `body/` | [child_full_body_4views_clay_turnaround.jpg](05_surface_realistic/body/child_full_body_4views_clay_turnaround.jpg) | 写实儿童全身四视角 3D 泥塑素体（大头身比、圆润腹臀与未定型骨标） |
| `body/` | [female_young_mannequin_front_back.jpg](05_surface_realistic/body/female_young_mannequin_front_back.jpg) | 青年女性正背面体表素体：锁骨、肩背肩胛、腰臀比与柔和起伏 |
| `body/` | [female_young_tpose_3views_clay_turnaround.png](05_surface_realistic/body/female_young_tpose_3views_clay_turnaround.png) | 青年女性 T-Pose 正/侧/背三视图纯白泥塑素体 |
| `body/` | [female_east_asian_fit_body_head_turnaround.png](05_surface_realistic/body/female_east_asian_fit_body_head_turnaround.png) | 东亚青年匀称女性正/侧/背全身 A-Pose + 头部三视图写实比例 |
| `body/` | [female_legs_feet_front_back.jpg](05_surface_realistic/body/female_legs_feet_front_back.jpg) | 女性双腿与双足正背面：膝盖软组织、小腿曲率、跟腱凹槽与脚趾 |
| `body/` | [male_athletic_muscular_4views_clay_turnaround.jpg](05_surface_realistic/body/male_athletic_muscular_4views_clay_turnaround.jpg) | 写实运动健美男性四视角 3D 泥塑素体（肩背倒三角与紧实下肢） |
| `body/` | [elderly_lean_male_3views_surface_sculpt.jpg](05_surface_realistic/body/elderly_lean_male_3views_surface_sculpt.jpg) | 老年/低体脂精瘦男性全身三视图：外露肋弓/锁骨、肌萎缩与皮肤垂坠 |
| `hand_foot/` | [hand_realistic_24poses_sculpt_sheet_4k.jpg](05_surface_realistic/hand_foot/hand_realistic_24poses_sculpt_sheet_4k.jpg) | 4K 写实手部 24 角度/握拳泥塑表（指节块面、掌垫折叠与伸肌腱凸起） |
| `hand_foot/` | [foot_realistic_8views_zbrush_sculpt.png](05_surface_realistic/hand_foot/foot_realistic_8views_zbrush_sculpt.png) | 写实足部八视角 ZBrush 雕刻（足背、足底、足弓、内外踝与五趾贴地） |

## 6. `06_surface_anime/` — L5/L6 二次元素体、简化解剖与拓扑（15 张）

| 子目录 | 文件 | 校准重点 |
| --- | --- | --- |
| `body_basemesh/` | [anime_female_wireframe_4views_basemesh.jpg](06_surface_anime/body_basemesh/anime_female_wireframe_4views_basemesh.jpg) | 二次元女性全身四边面布线四视图素体 |
| `body_basemesh/` | [anime_girl_orthographic_grid_3views.jpg](06_surface_anime/body_basemesh/anime_girl_orthographic_grid_3views.jpg) | 二次元少女标准网格正/侧/背正交比例三视图 |
| `body_basemesh/` | [anime_male_slim_student_tpose_3views.png](06_surface_anime/body_basemesh/anime_male_slim_student_tpose_3views.png) | 二次元修长少年/青年男 T-Pose 三视图素体 |
| `body_basemesh/` | [anime_petite_male_female_lowpoly_turnaround.jpg](06_surface_anime/body_basemesh/anime_petite_male_female_lowpoly_turnaround.jpg) | 二次元娇小/少男少女低模男女素体对照 + 简化头部块面 |
| `simplified_anatomy/` | [anime_female_colorcoded_blockout_4views_bust_hd.jpg](06_surface_anime/simplified_anatomy/anime_female_colorcoded_blockout_4views_bust_hd.jpg) | 高清二次元/风格化女性四视图 + 胸肩特写分色简化解剖体块 |
| `simplified_anatomy/` | [anime_female_stylized_anatomy_3views_sculpt_hd.jpg](06_surface_anime/simplified_anatomy/anime_female_stylized_anatomy_3views_sculpt_hd.jpg) | 高清风格化女性三视图简化胸廓/骨盆/四肢解剖体块雕塑 |
| `simplified_anatomy/` | [anime_male_colorcoded_simplified_blockout_3views.jpg](06_surface_anime/simplified_anatomy/anime_male_colorcoded_simplified_blockout_3views.jpg) | 1080p 风格化/二次元男性正/侧/背分色简化肌肉体块 |
| `simplified_anatomy/` | [anime_ribcage_pelvis_torso_legs_planes_chart.jpg](06_surface_anime/simplified_anatomy/anime_ribcage_pelvis_torso_legs_planes_chart.jpg) | 六视角胸廓、骨盆、躯干组合与腿部简化几何块面拆解图 |
| `head_face/` | [anime_head_clay_vs_planar_blockout_3views.jpg](06_surface_anime/head_face/anime_head_clay_vs_planar_blockout_3views.jpg) | 二次元头部正/3/4/侧面泥塑与低面颊-鼻-颌块面拆解一一对照 |
| `head_face/` | [anime_head_quad_topology_wireframe_3views.png](06_surface_anime/head_face/anime_head_quad_topology_wireframe_3views.png) | 二次元头部三视图纯四边面布线（眼眶、口轮匝与颊部环线） |
| `head_face/` | [anime_head_clay_3q_facial_planes.jpg](06_surface_anime/head_face/anime_head_clay_3q_facial_planes.jpg) | 二次元 3/4 视角脸型、鼻尖切面、颊弧与下颌转折泥塑标杆 |
| `hand_foot/` | [anime_hand_5stage_topology_progression.jpg](06_surface_anime/hand_foot/anime_hand_5stage_topology_progression.jpg) | 二次元/风格化手部由简到繁五阶段建模与拓扑演进 |
| `hand_foot/` | [anime_foot_5stage_topology_progression.jpg](06_surface_anime/hand_foot/anime_foot_5stage_topology_progression.jpg) | 二次元/风格化足部由简到繁五阶段建模与拓扑演进 |
| `hair/` | [anime_hair_3group_curve_blockout_guide.jpg](06_surface_anime/hair/anime_hair_3group_curve_blockout_guide.jpg) | 2K 二次元曲线发束大中小分组（前/侧/后 + 碎发与晶格贴合）流程 |
| `hair/` | [anime_hair_ponytail_bangs_wireframe_3q.png](06_surface_anime/hair/anime_hair_ponytail_bangs_wireframe_3q.png) | 二次元刘海与马尾多层网格线框拓扑 3/4 视角 |

## 7. `07_character_style/` — L7 写实 vs 二次元成品风格标杆（14 张）

| 风格 | 文件 | 校准重点 |
| --- | --- | --- |
| `realistic/` | [realistic_young_female_skin_pores_sss_render.jpg](07_character_style/realistic/realistic_young_female_skin_pores_sss_render.jpg) | 写实青年女性 3D 渲染：毛孔、T 区皮脂高光、毳毛、唇纹与柔和 SSS |
| `realistic/` | [realistic_athletic_male_skin_sss_portrait_render.jpg](07_character_style/realistic/realistic_athletic_male_skin_sss_portrait_render.jpg) | 写实壮年男性 3D 渲染：粗毛孔、鼻翼血色、耳部透光 SSS 与胡茬质感 |
| `realistic/` | [realistic_elderly_male_metahuman_wrinkles_sss.jpg](07_character_style/realistic/realistic_elderly_male_metahuman_wrinkles_sss.jpg) | 写实老年男性 MetaHuman 3D 渲染：老年斑、深皱纹、皮肤透光与松弛颈纹 |
| `realistic/` | [semi_realistic_asian_female_head_hair_sculpt.jpg](07_character_style/realistic/semi_realistic_asian_female_head_hair_sculpt.jpg) | 半写实东亚女性 3D 头部与发束泥塑（正/3/4 视角） |
| `realistic/` | [semi_realistic_male_head_planes_sculpt.png](07_character_style/realistic/semi_realistic_male_head_planes_sculpt.png) | 半写实青年男性 3/4 头部简化骨点与五官块面雕刻 |
| `realistic/` | [stylized_realistic_male_yone_turnaround.jpg](07_character_style/realistic/stylized_realistic_male_yone_turnaround.jpg) | 风格化写实男性多视角三视图：胸背肌体块、手绘质感、长发与硬表面配饰 |
| `anime/` | [anime_petite_child_bailu_apose_render.png](07_character_style/anime/anime_petite_child_bailu_apose_render.png) | 二次元萝莉/幼女体型（白露）A-Pose 3渲2 成品：~4.5 头身与圆润四肢 |
| `anime/` | [anime_girl_furina.jpg](07_character_style/anime/anime_girl_furina.jpg) | 二次元少女体型（芙宁娜）：清透 3渲2 面部光影与多层发束剪影 |
| `anime/` | [anime_adult_female_yae_miko.jpg](07_character_style/anime/anime_adult_female_yae_miko.jpg) | 二次元成女体型（八重神子）：修长头身比、肩颈线条与礼服轮廓 |
| `anime/` | [anime_teen_boy_yanqing_4views_turnaround.jpg](07_character_style/anime/anime_teen_boy_yanqing_4views_turnaround.jpg) | 二次元少年体型（彦卿）四视图 3渲2 成品：少年肩宽与面部比例 |
| `anime/` | [anime_tall_male_caelus_4views_turnaround.jpg](07_character_style/anime/anime_tall_male_caelus_4views_turnaround.jpg) | 二次元高挑青年男（穹）四视图 3渲2 成品：修长成男比例与赛璐璐明暗 |
| `anime/` | [anime_muscular_male_3views_cel_turnaround.jpg](07_character_style/anime/anime_muscular_male_3views_cel_turnaround.jpg) | 二次元高肌肉量男性正/背/侧三视图：赛璐璐色块化的胸背腹腿肌与前臂青筋 |
| `heroes/` | [warden_v3_concept.jpg](07_character_style/heroes/warden_v3_concept.jpg) | 磐（`warden` · 镇岳卫）V3 韩风高阶二次元主设定立绘：九头身哑光玄黑立领战袍、香槟古铜山岳肩甲、沧蓝内衬披风、冰银尾长发、六面菱形阵盾与雕塑方锤 |
| `heroes/` | [warden_v3_sheet.jpg](07_character_style/heroes/warden_v3_sheet.jpg) | 磐（`warden` · 镇岳卫）V3 正背设定表与道具拆解：重锤正视图、菱形阵盾正/侧剖面、左肩三层重肩甲局部与色板 |
