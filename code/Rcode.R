# flux ==================
library(tidyverse)
library(R.matlab)

# 20261103
mat_path <- "F:/data/分区统计flux_new_mesk.mat"
raw <- readMat(mat_path)
results_cell <- raw$results

# 转为规整数据框
df_raw <- as.data.frame(results_cell)
colnames(df_raw) <- c("region","period","param","mean_val","std_val","p05","p95")

# 列表解包转为常规数值/字符
df <- df_raw %>%
  mutate(
    region = sapply(region, unlist),
    period = sapply(period, unlist),
    param = sapply(param, unlist),
    mean_val = as.numeric(sapply(mean_val, unlist)),
    std_val = as.numeric(sapply(std_val, unlist))
  )

time_label_map <- tibble(
  period = c("2026","2039","2060","2078","2094"),
  x_label = c("2026\n(1.5 °C)","2039\n(2.0 °C)","2060\n(3.0 °C)","2078\n(4.0 °C)","2094\n(5.0 °C)"),
  order_id = 1:5
)

df_plot <- df %>%
  # 只保留5个升温时段
  filter(period %in% time_label_map$period) %>%
  left_join(time_label_map, by = "period") %>%
  mutate(
    x_label = factor(x_label, levels = time_label_map$x_label),
    param = factor(param, levels = c("I","CO2","Fpl","Flb","Fbm","Flm","Fml"))
  )


plot_bar_region <- function(sel_region, save_name){
  df_sub <- filter(df_plot, region == sel_region)
  
  # ===== 预计算I柱子0.66高度横线坐标数据
  dodge_width <- 0.8
  n_param <- 7
  single_w <- dodge_width / n_param
  # I是第1个参数，横向偏移量
  I_offset <- -3 * single_w
  
  line_df <- df_sub %>%
    filter(param == "I") %>%
    mutate(
      y_line = mean_val * 0.66 *1000,
      x_center = as.numeric(x_label) + I_offset,
      x_left  = x_center - single_w/2,
      x_right = x_center + single_w/2
    )
  
  p <- ggplot(df_sub, aes(x = x_label, y = mean_val*1000, fill = param)) +
    # 分组柱状图
    geom_col(position = position_dodge(width = 0.8), width = 0.7) +
    # 误差棒（均值±标准差）
    geom_errorbar(
      aes(ymin = (mean_val - std_val) * 1000, ymax = (mean_val + std_val) * 1000),
      position = position_dodge(width = 0.8),
      width = 0, linewidth = 0.1
    ) +
    # ===== 在I柱子内部 0.66高度画水平横线
    annotate(
      "segment",
      x = line_df$x_left,
      xend = line_df$x_right,
      y = line_df$y_line,
      yend = line_df$y_line,
      color = "black",
      linewidth = 0.1
    ) +
    labs(
      # x = "Warming levels",
      x = "Year (Corresponding to warming level)",
      y = expression(Process~flux~(gC~kg^-1~soil~day^-1)),
    ) +
    # ========== 核心：双层X轴
    scale_x_discrete(
      labels = time_label_map$x_label)+
    scale_fill_manual(
      values = c(
        "I"    = "#595959",    # Plant carbon input 深灰
        "Fpl"  = "#91A26A",    # Decomposition of POC 橄榄绿
        "Flb"  = "#D3BFA9",    # Microbial uptake 浅卡其
        "CO2"  = "#CABEEB",    # Microbial respiration 浅紫
        "Fbm"  = "#8E75D5",    # Microbial mortality 紫色
        "Flm"  = "#A78157",    # Adsorption to minerals 棕褐
        "Fml"  = "#7B9FA9"     # Desorption 蓝青色
      ),
      # 图例强制单行
      guide = guide_legend(nrow = 1, byrow = TRUE)
    ) +
    theme_bw() +
    theme(
      text = element_text(family = "sans",color = "black", size = 7),      # 全局字体
      axis.text = element_text(family = "sans", color = "black",size = 7), # 轴文字
      axis.title = element_text(family = "sans", color = "black",size = 7),# 轴标题
      # legend.text = element_text(family = "sans", color = "black",size = 7),# 图例文字
      # legend.title = element_blank(),# 图例标题
      plot.title = element_text(family = "sans", color = "black",size = 7, hjust = 0.5),
      # 1. 外框 纯黑
      panel.border = element_rect(color = "black", linewidth = 0.5, fill = NA),  # , linewidth = 0.8
      # 2. 坐标轴轴线 纯黑
      axis.line = element_line(color = "black", linewidth = 0),
      # 3. 刻度线（小短线）纯黑
      axis.ticks = element_line(color = "black", linewidth = 0.3),
      panel.grid = element_blank(),
      # ========== 图例底部单行排布关键设置 
      # legend.position = "bottom"
      legend.position = "none"   # 删除图例
    )
  return(p)
}


p1 <- plot_bar_region("Tropical_rainforest", "01_Tropical_rainforest_bar.png")
p2 <- plot_bar_region("Boreal_Eurasia", "02_Boreal_Eurasia_bar.png")
p3 <- plot_bar_region("Tundra_Eurasia", "03_Tundra_Eurasia_bar.png")

# 控制台查看
print(p1)
print(p2)
print(p3)

ggsave("F:/data/典型区通量随增温变化C1.pdf", plot = p1, width = 6.2, height = 3.6,units = "cm")
ggsave("F:/data/典型区通量随增温变化C2.pdf", plot = p2, width = 6.2, height = 3.6,units = "cm")
ggsave("F:/data/典型区通量随增温变化C3.pdf", plot = p3, width = 6.2, height = 3.6,units = "cm")



# 增长和减少区域的面积变化======
library(tidyverse)
library(R.matlab)
library(ggh4x) 
library(ggbreak) 
library(cowplot) 
library(patchwork)

# 
mat_path <- "F:/data/典型区面积变化.mat"
mat_data <- readMat(mat_path)
mj_km2 <- mat_data$mj.km2
stopifnot(dim(mj_km2) == c(8,5))

# 指定顺序命名行和列
rownames(mj_km2) <- c("TRZ", "BFZ", "AFZ", "TZ", "TRJ", "BFJ", "AFJ", "TJ")
colnames(mj_km2) <- c("1.5", "2.0", "3.0", "4.0", "5.0")

# 转成规范长表
area_long <- mj_km2 %>%
  as.data.frame() %>%
  rownames_to_column("Zone") %>% 
  pivot_longer(
    cols = -Zone,
    names_to = "warming",       
    values_to = "area_mj_km2"  
  ) %>%
  mutate(
    warming = factor(warming, levels = c("1.5","2.0","3.0","4.0","5.0"))
  )

# 查看结果
head(area_long, 10)

area_long <- area_long %>%
  mutate(
    trend  = str_extract(Zone, "[ZJ]$"),   
    region = str_remove(Zone, "[ZJ]$")    
  )%>%
  mutate(region = factor(region, levels = c("AF", "BF", "TR", "T")))

region_list <- c("TR","BF","AF","T")

# 绘制4个区域折线图 
plot_list <- map(region_list, function(rn){
  p_dat <- area_long %>% filter(region == rn)
  
  if(rn == "TR"){
    col <- "#E60000"
  } else if(rn == "BF"){
    col <- "#38A800"
  } else if(rn == "AF"){
    col <- "#0070FF"
  } else if(rn == "T"){
    col <- "#7F7F7F"
  } 
  
  ggplot(p_dat, aes(x = warming, y = area_mj_km2, 
                    color = trend, group = trend, linetype = trend, shape = trend)) +
    geom_line(linewidth = 0.2) +
    geom_point(size = 1) +
    # 配色、线型和你之前碳曲线保持一致
    scale_color_manual(
      values = c("Z"= col, "J"= col)
    ) +
    scale_linetype_manual(
      values = c("Z"="solid", "J"="dashed")
    ) +
    scale_shape_manual(
      values = c("Z" = 19, "J" = 17)
    ) +
    labs(
      x = "Warming levels (°C)",
      y = expression(Area~(km^2))
    ) +
    theme_bw(base_size =7, base_family = "sans") +
    theme(
      strip.text = element_text(size = 7),
      text = element_text(family = "sans",color = "black", size = 7),      # 全局字体
      axis.text = element_text(family = "sans", color = "black",size = 7), # 轴文字
      axis.title = element_text(family = "sans", color = "black",size = 7),# 轴标题
      legend.position = "none" ,  # 删除图例
      
      # 1. 外框 纯黑
      panel.border = element_rect(color = "black", linewidth = 0.4, fill = NA),  # , linewidth = 0.8
      # # 2. 坐标轴轴线 纯黑
      axis.line = element_line(color = "black", linewidth = 0),
      # 3. 刻度线（小短线）纯黑
      axis.ticks = element_line(color = "black",linewidth = 0.3),
      panel.grid = element_blank()
      
    )
})

# 查看
p1 <- plot_list[[1]] + scale_y_break(c(4.2e6, 4.7e6), scales = "free") # TR
p2 <- plot_list[[2]] + scale_y_break(c(3.8e6, 5.8e6), scales = "free") # BF
p3 <- plot_list[[3]] + scale_y_break(c(5.5e5, 2.05e6), scales = "free") # AF
p4 <- plot_list[[4]] + scale_y_break(c(2.11e7, 2.85e7), scales = "free") # T

ggsave("F:/data/面积TR.pdf", p1,
       width = 6, height = 4, units = "cm", dpi = 300)
ggsave("F:/data/面积BF.pdf", p2,
       width = 6, height = 4, units = "cm", dpi = 300)
ggsave("F:/data/面积AF.pdf", p3,
       width = 6, height = 4, units = "cm", dpi = 300)
ggsave("F:/data/面积T.pdf", p4,
       width = 6, height = 4, units = "cm", dpi = 300)



# fig4 转为PgC===============
# 加载包
library(ggplot2)
library(tidyr)
library(dplyr)

#  20261103
# 综合下
df_raw <- data.frame(
  T = c("2026 (1.5°C)", "2039 (2°C)", "2060 (3°C)", "2078 (4°C)", "2094 (5°C)"),
  # Tropical Rainforests
  Region1_SOC = c(-0.7089,-1.1537,-0.417,0.8263,1.9876),
  # Boreal Forests
  Region2_SOC = c(-3.3869,-6.9445,-10.38,-12.8979,-15.797),
  # Arctic Forests
  Region3_SOC = c(0.6529,1.8075,3.2541,3.8645,3.826),
  # Global Forests
  Region4_SOC = c(-5.5226,-9.3944,-8.0662,-5.5822,-4.2702)
)

# 仅变暖的结果
df_raw <- data.frame(
  T = c("2026 (1.5°C)", "2039 (2°C)", "2060 (3°C)", "2078 (4°C)", "2094 (5°C)"),
  # Tropical Rainforests
  Region1_SOC = c(0.096461922,0.218862057,0.484537929,0.775326669,0.988597631),
  # Boreal Forests
  Region2_SOC = c(-1.206263185,-2.62567091,-7.083173275,-12.18636703,-17.43682289),
  # Arctic Forests
  Region3_SOC = c(-0.144410685,-0.292118818,-0.934509814,-2.005537748,-3.249256134),
  # Global Forests
  Region4_SOC = c(-1.8111,-3.8589,-10.5891,-18.6613,-27.0525)
)


# 转为长格式，ggplot标准格式
df_long <- df_raw %>%
  pivot_longer(
    cols = -T,
    names_to = "Group",
    values_to = "SOC"
  ) %>%
  mutate(Group = factor(Group, levels = c("Region1_SOC", "Region2_SOC", "Region3_SOC", "Region4_SOC")))

Tdf_long <- Tdf_raw %>%
  pivot_longer(
    cols = -T,
    names_to = "Group",
    values_to = "SOC"
  ) %>%
  mutate(Group = factor(Group, levels = c("Region1_SOC", "Region2_SOC", "Region3_SOC", "Region4_SOC")))


p <- ggplot(df_long, aes(x = T, y = SOC, fill = Group)) +
  # 分组并排柱状图
  geom_col(
    position = position_dodge(width = 0.8),
    width = 0.7
  ) +
  # 0基准黑线（关键，和原图一致）
  geom_hline(yintercept = 0, linewidth = 0.4, colour = "black") +
  # 配色：浅橙 / 绿色 / 淡紫色
  scale_fill_manual(
    values = c(
      "Region1_SOC" = "#E60000",
      "Region2_SOC" = "#38A800",
      "Region3_SOC" = "#0070FF",
      "Region4_SOC" = "#7F7F7F"
    ),
    labels = c("Tropical region", "Subarctic region", "Arctic region", "Global") 
  ) +
  # Y轴范围
  scale_y_continuous(limits = c(-17, 5), breaks = seq(-20, 10, by = 5)) + # 综合有效区
  # scale_y_continuous(limits = c(-28, 5), breaks = seq(-30, 5, by = 5)) + # 仅变暖有效区
  # 坐标轴标签
  labs(
    x = "Year (Corresponding to warming level)",
    y = expression(Delta~SOC~(Pg~C))
  ) +
  theme_bw() +
  theme(
    text = element_text(family = "sans",color = "black", size = 7),      # 全局字体
    axis.text = element_text(family = "sans", color = "black",size = 7), # 轴文字
    axis.title = element_text(family = "sans", color = "black",size = 7),# 轴标题
    legend.text = element_text(family = "sans", color = "black",size = 7),# 图例文字
    # 图例放在图内部 左下
    legend.position = c(0.2, 0.2),
    legend.background = element_blank(),
    legend.title = element_blank(),  # 移除图例标题
    # 缩小图例色块方块
    legend.key.width = unit(0.3, "cm"),
    legend.key.height = unit(0.3, "cm"),
    # 1. 外框 纯黑
    panel.border = element_rect(color = "black", fill = NA),  # , linewidth = 0.8
    # # 2. 坐标轴轴线 纯黑
    # axis.line = element_line(color = "black"),
    # 3. 刻度线（小短线）纯黑
    axis.ticks = element_line(color = "black",linewidth = 0.4),
    panel.grid = element_blank()
  )

print(p)

ggsave("F:/Data/fig4a.pdf", p,
       width = 9, height = 5, units = "cm", dpi = 300)

ggsave("F:/Data/fig4b.pdf", p,
       width = 9, height = 5, units = "cm", dpi = 300)




# relative_importance===========================
# 20260825
df <- read_excel("F:/Data/relative_importance.xlsx",sheet = 'Summary')
df$param <- factor(df$param, levels = c('kb30', 'kl30', 'kp30', 'kq30', 'cue'))
df$envi <- factor(df$envi, levels = c('AI','BD1','BD2','CEC1','Clay1','Clay2','climate','elev','ET','LandCover',
                                      'MAP','MAT','Npp','PH1','PH2','Sand2','Silt1','Silt2','SOC1','SOC2','SR',
                                      'TN1','TN2', 'TP_0_10','TP_10_20','TP_20_30'))

target_factors <- c('kb30', 'kl30', 'kp30','kq30', 'cue')
df <- df[df$param %in% target_factors, ]

library(readxl)
library(dplyr)
library(ggplot2)
library(cowplot)   
library(scales)    
library(patchwork)


# 颜色设置
col_matmap <- "#1f78b4"   
col_elev   <- "#6a3d9a"  
col_plant   <- "#33a02c"   
col_other  <- "#b15928"   

# 颜色映射表
factor_color <- function(f) {
  if (f %in% c("MAT", "MAP","ET","AI","climate")) return(col_matmap)
  if (f %in% c("Npp","SR","LandCover")) return(col_plant)
  if (f == "elev") return(col_elev)
  return(col_other)
}

# 给每一行应用颜色
df$Color <- sapply(df$envi, factor_color)

library(latex2exp)

scale_x_discrete(labels = TeX(c("$BD_{0-20~cm}$")))

plot_one <- function(varname){
  
  d <- df %>% 
    filter(param == varname) %>%
    arrange(desc(value)) %>%              
    mutate(envi = factor(envi, levels = envi))   
  
  
  # 主柱状图
  p_main <- ggplot(d, aes(x = envi, y = value, fill = envi)) +
    geom_col(color = NA, width = 0.7) +
    scale_fill_manual(values = setNames(d$Color, d$envi)) +
    scale_x_discrete(labels = c(
      "elev" = "Elevation",
      "BD1"  = expression(BD["0-20"~cm]),
      "BD2"  = expression(BD["20-40"~cm]),
      "BD4" = expression(BD["60-80"~cm]),
      "BD5" = expression(BD["80-100"~cm]),
      "PH1" = expression(pH["0-20"~cm]),
      "PH2" = expression(pH["20-40"~cm]),
      "PH5" = expression(pH["80-100"~cm]),
      "SOC1" = expression(SOC["0-20"~cm]),
      "SOC2" = expression(SOC["20-40"~cm]),
      "SOC3" = expression(SOC["40-60"~cm]),
      "SOC4" = expression(SOC["60-80"~cm]),
      "SOC5" = expression(SOC["80-100"~cm]),
      
      "CEC1" = expression(CEC["0-20"~cm]),
      "CEC5" = expression(CEC["80-100"~cm]),
      
      "TN1"  = expression(TN["0-20"~cm]),
      "TN2"  = expression(TN["20-40"~cm]),
      
      "TP_0_10" = expression(TP["0-10"~cm]),
      "TP_10_20" = expression(TP["10-20"~cm]),
      "TP_20_30" = expression(TP["20-30"~cm]),
      "TP_30_100" = expression(TP["30-100"~cm]),
      
      "Sand1" = expression(Sand["0-20"~cm]),
      "Sand2" = expression(Sand["20-40"~cm]),
      "Sand3" = expression(Sand["40-60"~cm]),
      
      "Clay1" = expression(Clay["0-20"~cm]),
      "Clay2" = expression(Clay["20-40"~cm]),
      "Clay3" = expression(Clay["40-60"~cm]),
      "Clay4" = expression(Clay["60-80"~cm]),
      "Clay5" = expression(Clay["80-100"~cm]),
      
      "Silt1" = expression(Silt["0-20"~cm]),
      "Silt2" = expression(Silt["20-40"~cm]),
      "Silt4" = expression(Silt["60-80"~cm]),
      "Npp" = 'NPP',
      "climate" = 'Climate'
    ))+
    labs(y = "Relative importance") +
    theme_bw() +
    theme(
      legend.position = "none",
      axis.title.x = element_blank(),
      panel.grid.major = element_blank(), 
      panel.grid.minor = element_blank(),
      text = element_text(color = "black", size = 7),
      axis.text.x = element_text(angle = 90, size = 7, hjust=1, vjust=0.5, color = "black"), 
      axis.text.y = element_text(size = 7, color = "black"),
      axis.ticks.length = unit(0.1, "cm"),  
      panel.border = element_rect(color = "black", linewidth = 0.5, fill = NA),  
      axis.ticks = element_line(color = "black", linewidth = 0.3),
      plot.margin = margin(0, 0, 0, 0)      
    )
  
  # 饼图：合并相同颜色的扇区
  d_pie <- d %>% 
    mutate(
      Category = case_when(
        envi %in% c("MAT", "MAP","ET","AI","climate") ~ "Climate",
        envi == "elev" ~ "elev",
        envi %in% c("Npp","SR","LandCover") ~ "col_plant",
        TRUE ~ "Other"
      ),
      PieColor = case_when(
        Category == "Climate" ~ "#1f78b4",
        Category == "elev"    ~ "#6a3d9a",
        Category == "col_plant"    ~ "#33a02c",
        TRUE                  ~ "#b15928"  
      )
    ) %>%
    group_by(Category, PieColor) %>%     # 合并同类项
    summarise(value = sum(value), .groups = "drop")
  
  # 饼图
  p_pie <- ggplot(d_pie, aes(x = "", y = value, fill = Category)) +
    geom_col(width = 1, color = "white", linewidth = 0.1) +
    coord_polar("y") +
    scale_fill_manual(values = setNames(d_pie$PieColor, d_pie$Category)) +
    theme_void() +
    theme(legend.position = "none",
          axis.title.x = element_blank(),
          axis.title.y = element_blank(),
          plot.margin = margin(0, 0, 0, 0)    
    )
  
  # 让饼图变小并放到右上角
  p_final <- p_main + inset_element(p_pie, left = 0.55, bottom = 0.55, right = 0.95, top = 0.95)
  
  return(p_final)
}

p_kb30  <- plot_one("kb30")
p_kp30  <- plot_one('kp30')
p_kl30 <- plot_one('kl30')
p_kq30 <- plot_one('kq30')

p_cue <- plot_one('cue')


library(cowplot)

# 0-30cm
p_all <- plot_grid(
  p_kb30, p_kl30, p_kp30, p_kq30,
  ncol = 4,         
  hjust = -2, vjust = -2,  
  align = "h",    
  rel_widths = c(9+4,16,8,20)  
)

ggsave("F:/Data/RI_param.pdf", plot = p_all,
       device = cairo_pdf, 
       width = 18, height = 4.7,units = "cm")

ggsave("F:/Data/RI_cue.pdf", plot = p_cue,
       device = cairo_pdf, 
       width = 6, height = 6,units = "cm")




# Validation==============
param3 <- readMat("F:/Data/est.mat")  
print(param3)  
param3 <- param3$param3
param3 <- as.data.frame(param3)
param <- readMat("F:/Data/obs.mat")
param <- param$param
param <- as.data.frame(param)
param <- param[, c("V3", "V5", "V1", "V2")]

param0 <- readMat("F:/Data/obs2.mat") 
print(param0) 
param0 <- param0$kbd.obs.pri
param0 <- as.data.frame(param0)
param0 <- param0[, c("V1", "V2")]

param4 <- cbind(param, param3)
colnames(param4) <- c("kbd","kl","kp","kq","kbd83","kl83","kp83","kq83","kbd30","kl30","kp30","kq30","kbd20","kl20","kp20","kq20")  
param4$kbd=param0$V1
param4$kbd83=param0$V2

param4[param4 == 0] <- NaN
param4 <- param4[, -c(9:16)]   


# 13C
library(readxl)
file_path <- "F:/Data/param.xlsx"
target_sheet <- "Sheet7"

sy3 <- read_excel(
  path = file_path,
  sheet = target_sheet,
  range = cell_cols("A:I")  
)

colnames(sy3) <- c(
  "zz",        
  "kp_est",     
  "kp_obs",     
  "kbd_est_xz",  
  "kbd_obs_xz",  
  "kq_est",      
  "kq_obs",      
  "kl_est",      
  "kl_obs"       
)


p<-ggplot(data=param4,aes(x=log(kbd),y=log(kbd83)))+   
  geom_pointdensity(size=0.1)+  
  scale_colour_gradientn(colours=c("#FBFAFC", "#62419C"))+  #,name='Number of \ndata points'
  geom_point(data=subset(sy3, zz == "Matthew_etal"),aes(x=mean(log(kbd_est_xz)),y=log(kbd_obs_xz)), fill = "#00B0F6",size=1.5,shape=21)+ 
  geom_point(data=subset(sy3, zz == "Dafydd_etal"),aes(x=mean(log(kbd_est_xz)),y=log(kbd_obs_xz)), fill = "#E76BF3",size=1.5,shape=22)+ 
  geom_point(data=subset(sy3, zz == "Kristina_etal"),aes(x=mean(log(kbd_est_xz)),y=log(kbd_obs_xz)), fill = "#F8766D",size=1.5,shape=23)+ 
  geom_point(data=subset(sy3, zz == "Leuthold_etal"),aes(x=mean(log(kbd_est_xz)),y=log(kbd_obs_xz)), fill = "#00BF7D",size=1.5,shape=24)+ 
  geom_point(data=subset(sy3, zz == "Shabtai_etal"),aes(x=mean(log(kbd_est_xz)),y=log(kbd_obs_xz)), fill = "#A3A500",size=1.5,shape=25)+ 
  theme_bw()+ 
  theme(legend.position='none')+ 
  ylim(-10, 0)+
  xlim(-10, 0)+
  ylab(expression(log(italic(k)[italic(b)])~from~grid)) +
  xlab(expression(log(italic(k)[italic(b)])~from~literature)) +
  theme(
    axis.title =element_text(size=7,family="sans",margin = margin(t = 1),color='black'), 
    axis.text=element_text(size=7,family="sans",color='black'), 
    text = element_text(family = "sans"),
    panel.border = element_rect(color = "black", linewidth = 0.5, fill = NA),  # , linewidth = 0.8
    axis.ticks = element_line(color = "black", linewidth = 0.3),
    panel.grid = element_blank(), 
    plot.margin = margin(2, 2, 2, 2)  
  ) + 
  geom_abline(intercept = 0, slope = 1, linewidth=0.4,colour="blue", linetype="dashed")  #1:1线

ggsave("F:/Data/kb_v.pdf", plot = p, width = 4.5, height = 4,units = "cm")



p<-ggplot(data=param4,aes(x=log(kl),y=log(kl83)))+   
  geom_pointdensity(size=1)+  
  scale_colour_gradientn(colours=c("#FFF5F0", "#CC181E"))+  #,name='Number of \ndata points'
  geom_point(data=subset(sy3, zz == "Matthew_etal"),aes(x=mean(log(kl_est)),y=log(kl_obs)), fill = "#00B0F6",size=1.5,shape=21)+ 
  geom_point(data=subset(sy3, zz == "Dafydd_etal"),aes(x=mean(log(kl_est)),y=log(kl_obs)), fill = "#E76BF3",size=1.5,shape=22)+ 
  geom_point(data=subset(sy3, zz == "Kristina_etal"),aes(x=mean(log(kl_est)),y=log(kl_obs)), fill = "#F8766D",size=1.5,shape=23)+ 
  geom_point(data=subset(sy3, zz == "Leuthold_etal"),aes(x=mean(log(kl_est)),y=log(kl_obs)), fill = "#00BF7D",size=1.5,shape=24)+ 
  geom_point(data=subset(sy3, zz == "Shabtai_etal"),aes(x=mean(log(kl_est)),y=log(kl_obs)), fill = "#A3A500",size=1.5,shape=25)+ 
  theme_bw()+ 
  theme(legend.position='none')+ 
  ylim(-7, 1)+
  xlim(-7, 1)+
  ylab(expression(log(italic(k)[italic(l)])~from~grid)) +
  xlab(expression(log(italic(k)[italic(l)])~from~literature)) +
  theme(
    axis.title =element_text(size=7,family="sans",margin = margin(t = 1),color='black'), 
    axis.text=element_text(size=7,family="sans",color='black'),
    text = element_text(family = "sans"),
    panel.border = element_rect(color = "black", linewidth = 0.5, fill = NA),  # , linewidth = 0.8
    axis.ticks = element_line(color = "black", linewidth = 0.3),
    panel.grid = element_blank(), 
    plot.margin = margin(2, 2, 2, 2) 
  ) + 
  geom_abline(intercept = 0, slope = 1, linewidth=0.4,colour="blue", linetype="dashed") 

ggsave("F:/Data/kl_v.pdf", plot = p, width = 4.5, height = 4,units = "cm")



p<-ggplot(data=param4,aes(x=log(kp),y=log(kp83)))+   
  geom_pointdensity(size=1)+  
  scale_colour_gradientn(colours=c("#F7FCFC", "#00451C"))+  #,name='Number of \ndata points'
  geom_point(data=subset(sy3, zz == "Matthew_etal"),aes(x=mean(log(kp_est)),y=log(kp_obs)), fill = "#00B0F6",size=1.5,shape=21)+ 
  geom_point(data=subset(sy3, zz == "Dafydd_etal"),aes(x=mean(log(kp_est)),y=log(kp_obs)), fill = "#E76BF3",size=1.5,shape=22)+ 
  geom_point(data=subset(sy3, zz == "Kristina_etal"),aes(x=mean(log(kp_est)),y=log(kp_obs)), fill = "#F8766D",size=1.5,shape=23)+ 
  geom_point(data=subset(sy3, zz == "Leuthold_etal"),aes(x=mean(log(kp_est)),y=log(kp_obs)), fill = "#00BF7D",size=1.5,shape=24)+ 
  geom_point(data=subset(sy3, zz == "Shabtai_etal"),aes(x=mean(log(kp_est)),y=log(kp_obs)), fill = "#A3A500",size=1.5,shape=25)+ 
  theme_bw()+ 
  theme(legend.position='none')+ 
  ylim(-12, -6)+
  xlim(-12, -6)+
  ylab(expression(log(italic(k)[italic(p)])~from~grid)) +
  xlab(expression(log(italic(k)[italic(p)])~from~literature)) +
  theme(
    axis.title =element_text(size=7,family="sans",margin = margin(t = 1),color='black'), 
    axis.text=element_text(size=7,family="sans",color='black'), 
    text = element_text(family = "sans"),
    panel.border = element_rect(color = "black", linewidth = 0.5, fill = NA),  # , linewidth = 0.8
    axis.ticks = element_line(color = "black", linewidth = 0.3),
    panel.grid = element_blank(), 
    plot.margin = margin(2, 2, 2, 2)  
  ) + 
  geom_abline(intercept = 0, slope = 1, linewidth=0.4,colour="blue", linetype="dashed")  

ggsave("F:/Data/kp_v.pdf", plot = p, width = 4.5, height = 4,units = "cm")



p<-ggplot(data=param4,aes(x=log(kq),y=log(kq83)))+   
  geom_pointdensity(size=1)+  
  scale_colour_gradientn(colours=c("#F7FBFF", "#072F6B"))+  #,name='Number of \ndata points'
  geom_point(data=subset(sy3, zz == "Matthew_etal"),aes(x=mean(log(kq_est)),y=log(kq_obs)), fill = "#00B0F6",size=1.5,shape=21)+ 
  geom_point(data=subset(sy3, zz == "Dafydd_etal"),aes(x=mean(log(kq_est)),y=log(kq_obs)), fill = "#E76BF3",size=1.5,shape=22)+ 
  geom_point(data=subset(sy3, zz == "Kristina_etal"),aes(x=mean(log(kq_est)),y=log(kq_obs)), fill = "#F8766D",size=1.5,shape=23)+ 
  geom_point(data=subset(sy3, zz == "Leuthold_etal"),aes(x=mean(log(kq_est)),y=log(kq_obs)), fill = "#00BF7D",size=1.5,shape=24)+ 
  geom_point(data=subset(sy3, zz == "Shabtai_etal"),aes(x=mean(log(kq_est)),y=log(kq_obs)), fill = "#A3A500",size=1.5,shape=25)+ 
  theme_bw()+ 
  theme(legend.position='none')+ 
  ylim(-3, 8)+
  xlim(-3, 8)+
  ylab(expression(log(italic(k)[italic(q)])~from~grid)) +
  xlab(expression(log(italic(k)[italic(q)])~from~literature)) +
  theme(
    axis.title =element_text(size=7,family="sans",margin = margin(t = 1),color='black'), 
    axis.text=element_text(size=7,family="sans",color='black'), 
    text = element_text(family = "sans"),
    panel.border = element_rect(color = "black", linewidth = 0.5, fill = NA),  # , linewidth = 0.8
    axis.ticks = element_line(color = "black", linewidth = 0.3),
    panel.grid = element_blank(), 
    plot.margin = margin(2, 2, 2, 2)  
  ) + 
  geom_abline(intercept = 0, slope = 1, linewidth=0.4,colour="blue", linetype="dashed")  

ggsave("F:/Data/kq_v.pdf", plot = p, width = 4.5, height = 4,units = "cm")




