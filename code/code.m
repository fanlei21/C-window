%% Prediction
indir='F:\Data\param_mat\';
param_name = {'kb', 'kl', 'kp', 'kq', 'CUE'};
yt = {'2140','4160','6180','8100'};
hh = 1837283;  
param_SSP = single(zeros(hh,5,4)); % 5个变量 4个时间点
for ii =1:5
    for jj=1:4
        files = [indir, 'Global_',param_name{ii},'_SSP585_',yt{jj},'.mat'];
        temp = load(files);
        fieldNames = fieldnames(temp);
        originalVarName = fieldNames{1};
        temp2 = temp.(originalVarName);
        param_SSP(:,ii,jj)=temp2(:,3);
    end
end

NPP_SSP = single(zeros(1837283,4));
idh = 1;
for jj=1:4
	files = [indir, 'SSP585_',yt{jj},'的环境值.mat'];
	temp = load(files);
	fieldNames = fieldnames(temp);
	originalVarName = fieldNames{1};
	temp = temp.(originalVarName);
	NPP_SSP(:,idh)=temp(:,7);
	idh = idh+1;
end

% 只变一个变量预测值 取出对应的行=============
[c, ia, ib] = intersect(temp(:, 1:2), temp2(:, 1:2), 'rows');
NPP_SSP=NPP_SSP(ia,:);
temp=temp2;
load('F:\Data\param_mat\全球历史环境值.mat')
NPP_HIST = new_ENVI_hist(ia,7);

% 准备其他碳库数据====
info = geotiffinfo('F:\Data\temp.tif');
[lat,lon]=pix2latlon(info.RefMatrix,temp(:,1)+1,temp(:,2)+1); 

% Qmax
[Qmax0_30, R] = geotiffread('F:\data\param_mat\Qmax0-30cm.tif');
[row, col] = geographicToDiscrete(R, lat,lon);
Qmax0_30 = Qmax0_30(sub2ind(size(Qmax0_30), row, col)); 

% DOC  
[DOC, R] = geotiffread('F:\data\param_mat\DOC0-30cm_30-100cm.tif');   % 0-30cm 30-100cm 两层  
[row, col] = geographicToDiscrete(R, lat,lon); 
row(isnan(row)) = 1;
col(isnan(col)) = 1;
temp=DOC(:,:,1);
DOC30 = temp(sub2ind(size(temp), row, col)); 
clear DOC

% MAOC  
[MAOC0_30, R] = geotiffread('F:\data\param_mat\MAOC0-30cm.tif');  
[row, col] = geographicToDiscrete(R, lat,lon);
MAOC0_30 = MAOC0_30(sub2ind(size(MAOC0_30), row, col));

% POC 
[POC, R] = geotiffread('F:\data\param_mat\POC0-100cm每隔20cm一层.tif'); 
POC0_30 = mean(cat(3,POC(:,:,1),POC(:,:,1),POC(:,:,2)), 3,'omitnan');
clear POC
[row, col] = geographicToDiscrete(R, lat,lon); 
row(isnan(row)) = 1;
col(isnan(col)) = 1;
POC30 = POC0_30(sub2ind(size(POC0_30), row, col)); 
clear POC0_30

% MBC 
[mbc0_30, R] = geotiffread( 'F:\data\param_mat\MBC30cm.tif');
mask2 = (mbc0_30 <= 0);
mbc0_30(mask2) = NaN;
mbc0_30 = mbc0_30/1000; % gC kg-1Soil;
clear mask2
[row, col] = geographicToDiscrete(R, lat,lon);
row(isnan(row)) = 1;
col(isnan(col)) = 1;
mbc30 = mbc0_30(sub2ind(size(mbc0_30), row, col));
clear mbc0_30

% 合并初始值
wtchs30 = [POC30,DOC30,mbc30,MAOC0_30];
clear POC30 DOC30 mbc30 MAOC0_30

% 常数值
pi=0.66;
kml = 0.001; % g C kg-1 day-1

% 运行时间 
years = 20;
Nt=years*365; % 年

% 20260524 每年都有值
Global_cpool_pre30 = single(zeros(hh,4,80));   % 点 4个库 80年

% 目标年份
target_years = (2021:2100);

idd=1; % 截取时间点计数器
    % 每个时间段一个循环 21-40
    for tt = 1:4
        fprintf('year=%d\n',tt);
        kp30 = param_SSP(:,5,tt);
        kbd30 = param_SSP(:,1,tt);
        kq30 = param_SSP(:,7,tt);
        kl30 = param_SSP(:,3,tt);
        cue = param_SSP(:,9,tt);
        in0_30 = 3.474300E-03*NPP_SSP(:,tt) + 4.682669E-04;   % 全变和只变NPP的时候用这个数据

        % 修改后的参数
        k_temp30=[kp30,kbd30,kq30,kl30,cue,in0_30,repmat(pi, hh, 1),repmat(kml, hh, 1),Qmax0_30,wtchs30];
        nan_mask = any(isnan(k_temp30), 2);       % 标记含NaN的行
        neg_mask = any(k_temp30< 0, 2);          % 标记含负值的行
        target_rows = nan_mask | neg_mask; % 同时满足条件的行逻辑索引
        k_temp30(target_rows, :) = NaN;
        
        k_temp30=k_temp30(:,1:9);
        % 初始碳库
        % 用之前的平均最末尾的值，或者稳态值
        if tt ==1
            temp1 = wtchs30;
        end              
        for i2 = Nt*(tt-1) + 2: Nt*tt+1
            outCmodel1 = Cmodel_vectorized(temp1, k_temp30);
            temp1 = outCmodel1 + temp1;
            % 如果当前年在目标列表里，就保存数据
            if ismember(i2/365 + 2020, target_years)
                Global_cpool_pre30(:,:,idd) = temp1 - wtchs30;
                idd = idd + 1 
            end 
        end
    end

save('F:\data\全球碳库SSP预测0-30增量year.mat', 'Global_cpool_pre30');


%% 提取典型区，不同过程和碳库随着增温的变化
% 读取参数值
indir='F:\data\param_mat\';
param_name = {'kb', 'kl', 'kp', 'kq', 'CUE'};
yt = {'2140','4160','6180','8100'};
hh = 1837283;  
param_SSP = single(zeros(hh,5,4)); %   5个变量 4个时间点
for ii =1:5
    for jj=1:4
        files = [indir, 'Global_',param_name{ii},'_SSP585_',yt{jj},'.mat'];
        temp = load(files);
        fieldNames = fieldnames(temp);
        originalVarName = fieldNames{1};
        temp2 = temp.(originalVarName);
        param_SSP(:,ii,jj)=temp2(:,3);
    end
end

indir='F:\data\param_mat\';
load([indir, 'SSP126_2140的环境值.mat']);
info = geotiffinfo('F:\data\temp.tif');
[lat,lon]=pix2latlon(info.RefMatrix,envi_SSP126_2140(:,1)+1,envi_SSP126_2140(:,2)+1); % 之前的索引从0开始的,在MATLAB中需要加1
latlon = [lat,lon];
clear lat lon

param_hist = single(zeros(hh,5));
% 读取数据
[kbd_0_30, R] = geotiffread('F:\data\kb.tif');
[row, col] = geographicToDiscrete(R, latlon(:,1), latlon(:,2));  % 转换为栅格行列号
row(isnan(row)) = 1;
col(isnan(col)) = 1;
param_hist(:,1) = kbd_0_30(sub2ind(size(kbd_0_30), row, col)); %取出对应位置的值
clear kbd_0_30
[kl_0_30, ~] = geotiffread('F:\data\kl.tif');
param_hist(:,2) = kl_0_30(sub2ind(size(kl_0_30), row, col)); %取出对应位置的值
clear kl_0_30
[kp_0_30, ~] = geotiffread('F:\data\kp.tif');
param_hist(:,3) = kp_0_30(sub2ind(size(kp_0_30), row, col)); %取出对应位置的值
clear kp_0_30
[kq_0_30, ~] = geotiffread('F:\data\kq.tif');
param_hist(:,4) = kq_0_30(sub2ind(size(kq_0_30), row, col)); %取出对应位置的值
clear kq_0_30

% kbd 计算为kbd * MBC
% 只按0-30  30-100cm分层 单位 mgC kg-1Soil;
[mbc0_30, R2] = geotiffread( 'F:\data\param_mat\MBC30cm.tif');
mask2 = (mbc0_30 <= 0);
mbc0_30(mask2) = NaN;
mbc0_30 = mbc0_30/1000; % gC kg-1Soil;
clear mask2
[row, col] = geographicToDiscrete(R2, latlon(:,1), latlon(:,2));  % 转换为栅格行列号
row(isnan(row)) = 1;
col(isnan(col)) = 1;
param2_mbc0_30 = mbc0_30(sub2ind(size(mbc0_30), row, col)); %取出对应位置的值 
param_hist(:,1)=param_hist(:,1).*param2_mbc0_30;
clear mbc0_30 R2

% 加入CUE变量
% CUE 这个只用0-30cm单层的, 和MBC的分辨率一样
[CUE, R] = geotiffread('F:\data\param_mat\CUE_y.tif');
CUE(CUE<=0) = NaN;
[row, col] = geographicToDiscrete(R, latlon(:,1), latlon(:,2));  % 转换为栅格行列号
row(isnan(row)) = 1;
col(isnan(col)) = 1;
param2_cue = CUE(sub2ind(size(CUE), row, col)); %取出对应位置的值
param_hist(:,5) = param2_cue;
clear param2_cue CUE

kb = single(zeros([2160,4320,5]));
kl = single(zeros([2160,4320,5]));
kp = single(zeros([2160,4320,5]));
kq = single(zeros([2160,4320,5]));
cue = single(zeros([2160,4320,5]));
kb(:) = NaN;
kl(:) = NaN;
kp(:) = NaN;
kq(:) = NaN;
cue(:) = NaN;
for ii=1:length(envi_SSP126_2140)
    kb(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,1) = param_hist(ii,1);
    kl(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,1) = param_hist(ii,2);
    kp(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,1) = param_hist(ii,3);
    kq(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,1) = param_hist(ii,4);
    cue(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,1) = param_hist(ii,5);
    
    kb(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,2:5) = param_SSP(ii,1,:);
    kl(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,2:5) = param_SSP(ii,2,:);
    kp(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,2:5) = param_SSP(ii,3,:);
    kq(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,2:5) = param_SSP(ii,4,:);
    cue(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,2:5) = param_SSP(ii,5,:);
end

% ============================================
% 计算不同增温时间的各过程通量
% ============================================
% 前面的5个参数值保留继续用
kb = single(zeros([1837283,5]));
kl = single(zeros([1837283,5]));
kp = single(zeros([1837283,5]));
kq = single(zeros([1837283,5]));
cue = single(zeros([1837283,5]));
kb(:,1) = param_hist(:,1);
kl(:,1) = param_hist(:,2);
kp(:,1) = param_hist(:,3);
kq(:,1) = param_hist(:,4);
cue(:,1) = param_hist(:,5);
kb(:,2:5) = param_SSP(:,1,:);
kl(:,2:5) = param_SSP(:,2,:);
kp(:,2:5) = param_SSP(:,3,:);
kq(:,2:5) = param_SSP(:,4,:);
cue(:,2:5) = param_SSP(:,5,:);
clearvars -except kb kl kp kq cue

% 只有不是变NPP就用这个碳输入
load('F:\data\param_mat\全球历史环境值.mat')
NPP_HIST = new_ENVI_hist(:,7);
lat= new_ENVI_hist(:,1);
lon= new_ENVI_hist(:,2);
clear new_ENVI_hist

% Qmax
[Qmax0_30, R] = geotiffread('F:\data\param_mat\Qmax0-30cm.tif');
[row, col] = geographicToDiscrete(R, lat,lon);
Qmax0_30 = Qmax0_30(sub2ind(size(Qmax0_30), row, col)); 

% DOC  
[DOC, R] = geotiffread('F:\data\param_mat\DOC0-30cm_30-100cm.tif');   % 0-30cm 30-100cm 两层  
[row, col] = geographicToDiscrete(R, lat,lon); 
row(isnan(row)) = 1;
col(isnan(col)) = 1;
temp=DOC(:,:,1);
DOC30 = temp(sub2ind(size(temp), row, col)); 
clear DOC

% MAOC  
[MAOC0_30, R] = geotiffread('F:\data\param_mat\MAOC0-30cm.tif');  
[row, col] = geographicToDiscrete(R, lat,lon);
MAOC0_30 = MAOC0_30(sub2ind(size(MAOC0_30), row, col));

% POC 
[POC, R] = geotiffread('F:\data\param_mat\POC0-100cm每隔20cm一层.tif'); 
POC0_30 = mean(cat(3,POC(:,:,1),POC(:,:,1),POC(:,:,2)), 3,'omitnan');
clear POC
[row, col] = geographicToDiscrete(R, lat,lon); 
row(isnan(row)) = 1;
col(isnan(col)) = 1;
POC30 = POC0_30(sub2ind(size(POC0_30), row, col)); 
clear POC0_30

% MBC 
[mbc0_30, R] = geotiffread( 'F:\data\param_mat\MBC30cm.tif');
mask2 = (mbc0_30 <= 0);
mbc0_30(mask2) = NaN;
mbc0_30 = mbc0_30/1000; % gC kg-1Soil;
clear mask2
[row, col] = geographicToDiscrete(R, lat,lon);
row(isnan(row)) = 1;
col(isnan(col)) = 1;
mbc30 = mbc0_30(sub2ind(size(mbc0_30), row, col));
clear mbc0_30

% 合并初始值
wtchs30 = [POC30,DOC30,mbc30,MAOC0_30];
clear POC30 DOC30 mbc30 MAOC0_30

indir='F:\data\param_mat\';
yt = {'2140','4160','6180','8100'};
NPP_SSP = single(zeros(1837283,4));
idh = 1;
for jj=1:4
	files = [indir, 'SSP585_',yt{jj},'的环境值.mat'];
	temp = load(files);
	fieldNames = fieldnames(temp);
	originalVarName = fieldNames{1};
	temp = temp.(originalVarName);
	NPP_SSP(:,idh)=temp(:,7);
	idh = idh+1;
end

in0_30 = single(zeros(1837283,5));
in0_30(:,1) = 3.474300E-03*NPP_HIST + 4.682669E-04;  
in0_30(:,2:5) = 3.474300E-03*NPP_SSP + 4.682669E-04;  
clear NPP_HIST NPP_SSP

% 常数值
pi=0.66;
kml = 0.001; % g C kg-1 day-1
kml = repmat(kml, 1837283, 1);
    
load('F:\data\param_mat\全球碳库SSP预测0-30增量.mat')

target_years = [2026, 2039, 2060, 2078, 2094];
Global_cpool_pre30 = Global_cpool_pre30(:,:,target_years-2020);
Global_cpool_pre30 = Global_cpool_pre30+wtchs30;

flux = single(zeros(1837283,7,6)); % 7个通量，6个时间点

for i =1:6
    if i == 1       
        % 历史碳库
        P = wtchs30(:,1);
        L = wtchs30(:,2);
        B = wtchs30(:,3);
        M = wtchs30(:,4);
        tt=1;
    end
    if i == 2 || i == 3 
        % 未来碳库
        P = Global_cpool_pre30(:,1,i-1);
        L = Global_cpool_pre30(:,2,i-1);
        B = Global_cpool_pre30(:,3,i-1);
        M = Global_cpool_pre30(:,4,i-1);
        tt=2;
    end
    if i == 4 
        % 未来碳库
        P = Global_cpool_pre30(:,1,i-1);
        L = Global_cpool_pre30(:,2,i-1);
        B = Global_cpool_pre30(:,3,i-1);
        M = Global_cpool_pre30(:,4,i-1);
        tt=3;
    end
    if i == 5 
        % 未来碳库
        P = Global_cpool_pre30(:,1,i-1);
        L = Global_cpool_pre30(:,2,i-1);
        B = Global_cpool_pre30(:,3,i-1);
        M = Global_cpool_pre30(:,4,i-1);
        tt=4;
    end
	if i == 6 
        % 未来碳库
        P = Global_cpool_pre30(:,1,i-1);
        L = Global_cpool_pre30(:,2,i-1);
        B = Global_cpool_pre30(:,3,i-1);
        M = Global_cpool_pre30(:,4,i-1);
        tt=5;
    end
    % 向量化计算通量（.*表示元素乘法）
    klm = kml.*kq(:,tt);  % 元素乘法
    Fpl = kp(:,tt).*P;
    Fbm = kb(:,tt).*B;   % ,注意这里的kbd为kbd*mbc
    Fml = kml.*M./Qmax0_30;
    Flm = klm.*L.*(1-M./Qmax0_30);
    Flb = kl(:,tt).*L;
    CO2 = (1-cue(:,tt)).*Flb;
    flux(:,:,i) = [in0_30(:,tt),CO2,Fpl,Flb,Fbm,Flm,Fml];
end
clearvars -except flux

I = single(zeros([2160,4320,6]));
CO2 = single(zeros([2160,4320,6]));
Fpl = single(zeros([2160,4320,6]));
Flb = single(zeros([2160,4320,6]));
Fbm = single(zeros([2160,4320,6]));
Flm = single(zeros([2160,4320,6]));
Fml = single(zeros([2160,4320,6]));
I(:) = NaN;
CO2(:) = NaN;
Fpl(:) = NaN;
Flb(:) = NaN;
Fbm(:) = NaN;
Flm(:) = NaN;
Fml(:) = NaN;

indir='F:\data\param_mat\';
load([indir, 'SSP126_2140的环境值.mat']);
for ii=1:length(envi_SSP126_2140)
    I(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,:) = flux(ii,1,:);
    CO2(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,:) = flux(ii,2,:);
    Fpl(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,:) = flux(ii,3,:);
    Flb(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,:) = flux(ii,4,:);
    Fbm(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,:) = flux(ii,5,:);
    Flm(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,:) = flux(ii,6,:);
    Fml(envi_SSP126_2140(ii,1)+1,envi_SSP126_2140(ii,2)+1,:) = flux(ii,7,:);
end

clearvars -except I CO2 Fpl Flb Fbm Flm Fml
sz = size(CO2);
FLUX = zeros(sz(1), sz(2), sz(3), 7, 'single');
FLUX(:,:,:,1) = I;
FLUX(:,:,:,2) = CO2;
FLUX(:,:,:,3) = Fpl;
FLUX(:,:,:,4) = Flb;
FLUX(:,:,:,5) = Fbm;
FLUX(:,:,:,6) = Flm;
FLUX(:,:,:,7) = Fml;
clearvars -except FLUX


% 20261103
% 用的新掩膜
[mask, ~] = geotiffread('F:\data\MASK3.tif');
 % 1 热带雨林  2 北方森林  3 北极森林
% 新加的一个掩膜 去除苔原和一些土地类型 2026 09 16
[EAS, ~] = geotiffread('F:\data\EAS重采样.tif');  % 掩膜掉10 11 12 20 30 190 200 201 202 210 220
[KOP, ~] = geotiffread('F:\data\KOP重采样.tif');  % 掩膜掉29
% 条件1：TOC301_5为NaN
[TOC301_5, ~] = geotiffread('F:\data\全球碳库SSP预测30_1.5C增量TOC.tif');
cond1 = isnan(TOC301_5);
% 条件2：EAS属于指定类别
% 保留了森林草地和灌木
sl = [40,50,60,61,62,70,71,72,80,81,90,100,110,120,121,122,130,140,150,151,152,153,160,170];
cond2 = ismember(EAS, sl);
% 条件3：KOP等于29
cond3 = (KOP == 29);
% 三者并集：任意条件成立则掩膜位置为0
mask_union = cond1 | ~cond2 | cond3;
% 生成最终掩膜：mask=0为剔除，mask=1为保留
mask = mask .* uint8(~mask_union);

% 1. 定义参数和区域列表
% 区域编号
regions = [1 2 3]; % 合并相同气候区
region_names = {'Tropical_rainforest','Boreal_Eurasia','Tundra_Eurasia'}; % 合并相同气候区

% 变量名
carbon_vars = {'kb','kl','kp','kq','cue'};

% 时间点标签（对应第4维/第3维）
time_env = {'hist','2020-2040','2040-2060','2060-2080','2080-2100'};


% 初始化结果存储
results = [];

% 2. 遍历每个区域，提取并统计
for r = 1:length(regions)
    rid = regions(r);
    mask_rid = (mask == rid);  % 当前区域的掩膜（逻辑矩阵）
    for t = 1:length(time_env)
        for v = 1:length(carbon_vars)
            % 提取当前碳库、当前时间点、当前区域的所有像元值
            data = FLUX(:,:,t,v);
            values = data(mask_rid);
            values = values(~isnan(values)); % 去除 NaN
            q1 = prctile(values,25);
            q3 = prctile(values,75);
            iqr = q3 - q1;
            lower = q1 - 1.5*iqr;
            upper = q3 + 1.5*iqr;
            idx_ok = (values>=lower)&(values<=upper);
            values=values(idx_ok);            
            if isempty(values)
                mean_val = NaN; std_val = NaN; p05_val = NaN; p95_val = NaN;
            else
                mean_val = mean(values);
                std_val = std(values);
                p05_val = prctile(values,5);
                p95_val = prctile(values,95);
            end
            
            results = [results;
                {region_names{r}, time_env(t), carbon_vars{v},... % time_labels{t}, ...
                mean_val, std_val, p05_val, p95_val}];
        end
    end
end

save('F:\data\分区统计flux_new_mesk.mat', 'results', '-v6');     


%% 统计随增温，碳源汇的面积变化
% 20261015
[TOC301_5, R] = geotiffread('F:\data\全球碳库SSP预测30_1.5C增量TOC.tif');
[TOC302, ~] = geotiffread('F:\data\全球碳库SSP预测30_2.0C增量TOC.tif');
[TOC303, ~] = geotiffread('F:\data\全球碳库SSP预测30_3.0C增量TOC.tif');
[TOC304, ~] = geotiffread('F:\data\全球碳库SSP预测30_4.0C增量TOC.tif');
[TOC305, ~] = geotiffread('F:\data\全球碳库SSP预测30_5.0C增量TOC.tif');

% 典型区掩膜======================
[mask, ~] = geotiffread('F:\data\MASK3.tif');
 % 1 热带雨林  2 北方森林  3 北极森林

% 新加的一个掩膜 去除苔原和一些土地类型 2026 09 16
[EAS, ~] = geotiffread('F:\data\EAS重采样.tif');  % 掩膜掉10 11 12 20 30 190 200 201 202 210 220
[KOP, ~] = geotiffread('F:\data\KOP重采样.tif');  % 掩膜掉29
% 条件1：TOC301_5为NaN
cond1 = isnan(TOC301_5);
% 条件2：EAS属于指定类别
% 保留了森林草地和灌木
sl = [40,50,60,61,62,70,71,72,80,81,90,100,110,120,121,122,130,140,150,151,152,153,160,170];
cond2 = ismember(EAS, sl);
% 条件3：KOP等于29
cond3 = (KOP == 29);
% 三者并集：任意条件成立则掩膜位置为0
mask_union = cond1 | ~cond2 | cond3;
% 生成最终掩膜：mask=0为剔除，mask=1为保留
mask = mask .* uint8(~mask_union);
mask(mask==0)=15;

% 1. 定义参数和区域列表
% 区域编号
regions = [1 2 3]; % 合并相同气候区
region_names = {'Tropical_Rainforests','Boreal_Forests','Arctic_Forests'}; % 合并相同气候区

nrow = R.RasterSize(1);
ncol = R.RasterSize(2);
% 获取经纬度边界
latlim = R.LatitudeLimits;
lonlim = R.LongitudeLimits;

% 生成每个像元中心纬度矩阵
[~,latMat] = meshgrid( linspace(lonlim(1),lonlim(2),ncol), ...
                       linspace(latlim(2),latlim(1),nrow) );
% 像元地理步长(度)
dlat_deg = abs( diff(latlim) ) / (nrow-1);
dlon_deg = abs( diff(lonlim) ) / (ncol-1);

dlat_rad = deg2rad(dlat_deg);
dlon_rad = deg2rad(dlon_deg);

info = geotiffinfo('F:\data\temp.tif');
a = info.SemiMajor;
b = info.SemiMinor;
e2 = (a^2 - b^2)/a^2;  % 偏心率平方

lat_rad = deg2rad(latMat);
sinlat = sin(lat_rad);

% 子午圈曲率半径 M
M = a*(1-e2)./( (1 - e2*sinlat.^2).^(3/2) );
% 卯酉圈曲率半径 N
N = a ./ sqrt(1 - e2*sinlat.^2);

% 椭球下网格面积 
cellArea_m2 = M .* N .* cos(lat_rad) .* dlat_rad .* dlon_rad;
cellArea_m2 = cellArea_m2 / 1e6;

nTime    = 5;   % 5套情景
mj_km2 = nan(8, nTime);  % 4个区域*2 增加减少 5个温度
    for t = 1:nTime
        % 去除异常值
        switch t
            case 1
                TOC30 = TOC301_5;
                TOC30(TOC30 < -8 | TOC30 > 3) = NaN;
            case 2
                TOC30 = TOC302;
                TOC30(TOC30 < -16 | TOC30 > 8) = NaN;
            case 3
                TOC30 = TOC303;
                TOC30(TOC30 < -25 | TOC30 > 15) = NaN;
            case 4
                TOC30 = TOC304;
                TOC30(TOC30 < -30 | TOC30 > 20) = NaN;
            case 5
                TOC30 = TOC305;
                TOC30(TOC30 < -35 | TOC30 > 25) = NaN;
        end
        mj_km2(1,t) = sum(cellArea_m2(mask == 1 & TOC30 > 0)); 
        mj_km2(2,t) = sum(cellArea_m2(mask == 2 & TOC30 > 0)); 
        mj_km2(3,t) = sum(cellArea_m2(mask == 3 & TOC30 > 0)); 
        mj_km2(4,t) = sum(cellArea_m2(mask_union == 0 & TOC30 > 0));
        mj_km2(5,t) = sum(cellArea_m2(mask == 1 & TOC30 < 0));
        mj_km2(6,t) = sum(cellArea_m2(mask == 2 & TOC30 < 0));
        mj_km2(7,t) = sum(cellArea_m2(mask == 3 & TOC30 < 0));
        mj_km2(8,t) = sum(cellArea_m2(mask_union == 0 & TOC30 < 0));
    end

save('F:\data\典型区面积变化.mat', 'mj_km2', '-v6');


% ====================================================================================
% % Parameter estimation 0.008333 0-30cm
% ====================================================================================
%  BD g cm-3 from wise_30sec_v1
[BD1, ~] = geotiffread('F:\data\BULK_wD1.tif');
[BD2, ~] = geotiffread('F:\data\BULK_wD2.tif');
[BD3, ~] = geotiffread('F:\data\BULK_wD3.tif');
[BD4, ~] = geotiffread('F:\data\BULK_wD4.tif');
[BD5, ~] = geotiffread('F:\data\BULK_wD5.tif');
% 436 - 16635  80--55度
BD1 = BD1(436:16635,1:43200);
BD2 = BD2(436:16635,1:43200);
BD3 = BD3(436:16635,1:43200);
BD4 = BD4(436:16635,1:43200);
BD5 = BD5(436:16635,1:43200);
mask = (BD1 <= 0) | (BD2 <= 0) | (BD3 <= 0) | (BD4 <= 0) | (BD5 <= 0);
BD1(mask) = NaN;
BD2(mask) = NaN;
BD3(mask) = NaN;
BD4(mask) = NaN;
BD5(mask) = NaN;
clear mask


% NPP  g C m-2 y-1. Offset coefficient 10
[NPP, ~] = geotiffread('H:/data/NPP.tif');
% 1 - 16200  80--55度
NPP = NPP(1:16200,:,:);
NPP1 = NPP(:,:,1);
NPP2 = NPP(:,:,2);
clear NPP
NPP1 = double(NPP1);
NPP2 = double(NPP2);
NPP1(NPP1==32767) = NaN;
NPP2(NPP2==32767) = NaN;

% g C m-2 y-1 --> g C kg-1 day-1
NPP1 = NPP1/10./(BD1*100*100*20/1000)/365;
NPP2 = NPP2/10./(BD2*100*100*20/1000)/365;

I0_30 = mean(cat(3,NPP1,NPP1,NPP2), 3,'omitnan');
clear NPP1 NPP2 

% POC from zhou et al NC kg C m-2, 0.5 
[POC20, ~] = geotiffread('H:\data\POC0-20cm.tif');
[POC40, ~] = geotiffread('H:\data\POC20-40cm.tif');
mask2 = (POC20<=0) | (POC40 <= 0);
POC20(mask2) = NaN;
POC40(mask2) = NaN;

clear mask2
POC20 = POC20(8:277,:,:);
POC40 = POC40(8:277,:,:);

% resampling
POC0_20 = imresize(POC20, [16200 43200], 'nearest');  
POC20_40 = imresize(POC40, [16200 43200], 'nearest');

% kg C m2 --> g C kg-1
POC0_20 = POC0_20./(BD1*100*100*20/1000).*1000;
POC20_40 = POC20_40./(BD2*100*100*20/1000).*1000;

% mean
POC0_30 = mean(cat(3,POC0_20,POC0_20,POC20_40), 3,'omitnan');
clear POC0_20 POC20_40 POC20 POC40

% DOC from XuXiaofeng  
% 0-30cm g C m-2，0.5 
[DOC0_30, ~] = geotiffread('H:\data\DOC.tif'); 
DOC0_30(DOC0_30 <= 0) = NaN;
BD30 = mean(cat(3,BD1,BD1,BD2), 3,'omitnan');
% g C m2 --> g C kg-1
DOC0_30 = DOC0_30./(BD30*100*100*30/1000);
clear BD1 BD2 

% GR 0-30cm
[GR0_30, ~] = geotiffread('I:\data\GR_y.tif');
GR0_30(GR0_30 <= 0) = NaN;
GR0_30 = GR0_30(436:16635,:);
% g C m-2 d-1  g kg-1 d-1
GR0_30 =GR0_30./((BD30*100*100*30)/1000); 

% MAOC   from Global stocks and capacity of mineral-associated soil organic carbon
% kgC/m2 georgou NC
[MAOC0_30, ~] = geotiffread('H:\data\MAOC.tif'); 
MAOC0_30(MAOC0_30 <= 0) = NaN;
%  kg C m2 --> g C kg-1; 
MAOC0_30 = MAOC0_30./(BD30*100*100*30/1000)*1000;

% Qmax from Global stocks and capacity of mineral-associated soil organic carbon
% kgC/m2 georgou NC
[Qmax0_30, ~] = geotiffread('H:\data\Qmax0-30cm.tif');  
Qmax0_30(Qmax0_30 <= 0) = NaN;
% kg C m2 --> g C kg-1; 
Qmax0_30 = Qmax0_30./(BD30*100*100*30/1000)*1000;
clear BD30 

% MBC
% 0-30 mgC kg-1Soil; 
[mbc0_30, ~] = geotiffread( 'J:\data\MBC30cm.tif');
mask2 = (mbc0_30 <= 0);
mbc0_30(mask2) = NaN;
mbc0_30 = mbc0_30/1000; % gC kg-1Soil;
clear mask2
% 436 - 16635  80--55
mbc0_30 = mbc0_30(436:16635,:);

% CUE 0-30cm
info = geotiffinfo('J:\data\CUE_y.tif');
[CUE, R] = geotiffread('J:\data\CUE_y.tif');
CUE(CUE<=0) = NaN;
CUE = CUE(436:16635,:);

% kb
kbd_0_30 = GR0_30./(mbc0_30);  
clear GR0_30

% kl = KB*MBC/(CUE*DOC)
kl_0_30=kbd_0_30.*(mbc0_30)./(CUE.*DOC0_30); % CUE用一个值，实际是0-30的
clear mbc0_30 CUE

% POC Pi=0.6 REF:Improved global-scale predictions of soil carbon stocks with Millennial Version 2
pi=0.66;
kp_0_30=pi.*I0_30./POC0_30;
clear I0_30 POC0_30 

% kq=klm/kml,Qmax
kq_0_30 = (MAOC0_30./Qmax0_30)./(DOC0_30.*(1-MAOC0_30./Qmax0_30)); 
clear DOC0_30 Qmax0_30 MAOC0_30

% 多个深度合并为一个文件
kbd = cat(3, kbd_0_30, kbd_30_100);
clear kbd_0_30 kbd_30_100
kl = cat(3, kl_0_30, kl_30_100);
clear kl_0_30 kl_30_100
kp = cat(3, kp_0_30, kp_30_100);
clear kp_0_30 kp_30_100
kq = cat(3, kq_0_30, kq_30_100);
clear kq_0_30 kq_30_100

R.LatitudeLimits=[-55   80];
R.RasterSize=[16200 43200];
info.Height=16200;
geotiffwrite('H:\data\kb.tif',kbd_0_30,R, 'GeoKeyDirectoryTag', info.GeoTIFFTags.GeoKeyDirectoryTag)
geotiffwrite('H:\data\kl.tif',kl_0_30,R, 'GeoKeyDirectoryTag', info.GeoTIFFTags.GeoKeyDirectoryTag)
geotiffwrite('H:\data\kp.tif',kp_0_30,R, 'GeoKeyDirectoryTag', info.GeoTIFFTags.GeoKeyDirectoryTag)
geotiffwrite('H:\data\kq.tif',kq_0_30,R, 'GeoKeyDirectoryTag', info.GeoTIFFTags.GeoKeyDirectoryTag)


%% 模型公式
% 参数：I kp kbd kq(klm kml) kl cue 
function out = Cmodel_vectorized(Cpool, para)
    % 输入说明：
    % Cpool - 120x5矩阵 [P,L,B,M,CO2pool]（每行一个时间步）
    % para - 120x9矩阵 [kp,kbd,kq,kl,cue,in,pi,kml,qmax]（每行对应时间步参数）
    
    % 提取各碳库（自动广播为120x1向量）
    P = Cpool(:,1);
    L = Cpool(:,2);
    B = Cpool(:,3);
    M = Cpool(:,4);
    
    % 参数解包（每列对应一个参数）
    pi_val = para(:,7);
    kp = para(:,1);
    kbd = para(:,2);
    kq = para(:,3);
    kml = para(:,8);
    klm = kml.*kq;  
    qmax = para(:,9);
    kl = para(:,4);
    cue = para(:,5);
    in_val = para(:,6);
    
    % 向量化计算通量
    Fpl = kp.*P;
    Fbm = kbd.*B;  
    Fml = kml.*M./qmax;
    Flm = klm.*L.*(1-M./qmax);
    Flb = kl.*L;
    
    % 计算输出
    out = [pi_val.*in_val - Fpl, ...
          (1-pi_val).*in_val + Fpl + Fbm + Fml - Flm - Flb, ...
          cue.*Flb - Fbm, ...
          Flm - Fml];
end


