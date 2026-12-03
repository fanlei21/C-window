import pandas as pd
import numpy as np
import matplotlib.pyplot as plt
import os
import pickle
import copy
import random
from scipy.io import savemat, loadmat
from osgeo import gdal
from osgeo import osr
# 预测全球的未来参数图

def arr2raster(arr, raster_file, prj=None, trans=None):
    """
    将数组转成栅格文件写入硬盘
    :param arr: 输入的mask数组 ReadAsArray()
    :param raster_file: 输出的栅格文件路径
    :param prj: gdal读取的投影信息 GetProjection()，默认为空
    :param trans: gdal读取的几何信息 GetGeoTransform()，默认为空
    :return:
    """
    # 判断栅格数据的数据类型
    if 'int8' == arr.dtype.name:
        datatype = gdal.GDT_Byte
    elif 'int16' == arr.dtype.name:
        datatype = gdal.GDT_Int16
    elif 'uint16' == arr.dtype.name:
        datatype = gdal.GDT_UInt16
    elif 'int32' == arr.dtype.name:
        datatype = gdal.GDT_Int32
    elif 'float32' == arr.dtype.name:
        datatype = gdal.GDT_Float32
    else:
        datatype = gdal.GDT_Float64

    # 判读数组维数
    if len(arr.shape) == 3:
        im_bands, im_height, im_width = arr.shape
    else:
        im_bands, (im_height, im_width) = 1, arr.shape

    driver = gdal.GetDriverByName('GTiff')
    # options=["TILED=YES", "COMPRESS=LZW"] 压缩数据
    dst_ds = driver.Create(raster_file, im_width, im_height, im_bands, datatype, options=["TILED=YES", "COMPRESS=LZW"])

    if prj:
        dst_ds.SetProjection(prj)  # 写入投影
    if trans:
        dst_ds.SetGeoTransform(trans)  # 写入仿射变换参数

    # 将数组的各通道写入图片
    if im_bands == 1:
        dst_ds.GetRasterBand(1).WriteArray(arr)  # 写入数组数据
    else:
        for ii in range(im_bands):
            dst_ds.GetRasterBand(ii + 1).WriteArray(arr[ii])

    del dst_ds
    # dst_ds.FlushCache()
    # dst_ds = None
    print("successfully convert array to raster")


def rowcol_to_lonlat(extend, row, col):
    """
    行列数转经纬度
    :param extend: 图像的空间范围
    :param row: 行数
    :param col: 列数
    :return: 图上行列号(row, col)对应的影像经纬度坐标(lon, lat)
    """
    lon = extend[0] + col * extend[1] + row * extend[2]
    lat = extend[3] + col * extend[4] + row * extend[5]
    return lon, lat


def lonlat_to_rowcol(extend, lon, lat):
    """
    经纬度或者投影坐标转行列数
    :param extend: 图像的空间范围
    :param lon: 经度坐标
    :param lat: 纬度坐标
    :return: 经纬度坐标(lon, lat)对应的影像图上行列号(row, col)
    """
    #
    col = int((lon - extend[0] + extend[1] / 2) / extend[1])  # 列
    row = int((lat - extend[3] + extend[5] / 2) / extend[5])  # 行
    return row, col


def process_excel_data(file_path, sheet_name):
    """
    读取Excel文件并处理数据，将特定列的字母转换为数字
    """
    try:
        # 读取Excel文件
        df = pd.read_excel(file_path, sheet_name=sheet_name, header=None)

        # 将数据转换为字符串类型
        NEWSUID = df.astype(str)

        # 提取第5列的数据（索引为4），从第2行开始（索引为1）
        CODE = NEWSUID.iloc[1:, 4].copy()  # 第5列索引为4

        # 将字母转换为对应的数字
        CODE[CODE == 'A'] = '1'
        CODE[CODE == 'B'] = '2'
        CODE[CODE == 'C'] = '3'
        CODE[CODE == 'D'] = '4'
        CODE[CODE == 'E'] = '5'

        # 将处理后的数据转换为数值类型
        CODE = pd.to_numeric(CODE, errors='coerce')

        # 返回原始数据和处理后的CODE
        wise30 = df.iloc[1:, :].values  # 数值数据，从第2行开始
        NEWSUID_str = NEWSUID.iloc[1:, :].values  # 字符串数据，从第2行开始

        return wise30, NEWSUID_str, CODE

    except FileNotFoundError:
        print(f"错误：找不到文件 {file_path}")
        return None, None, None
    except Exception as e:
        print(f"处理文件时发生错误：{e}")
        return None, None, None


def read_and_process_excel(file_path, sheet_name):
    """
    读取Excel文件并处理数据

    参数:
    file_path: Excel文件路径
    sheet_name: 工作表名称

    返回:
    wD1: 数值数据
    NEWSUID: 字符串数据
    pscl_wD1: 转换后的数值数组
    NEWSUID_wD1: 第一列数据
    """
    try:
        # 读取Excel文件
        print(f"正在读取文件: {file_path}")
        df = pd.read_excel(file_path, sheet_name=sheet_name, header=None)

        # 将数据转换为字符串类型
        NEWSUID = df.astype(str)

        # 提取第23列的数据（索引为22），从第2行开始（索引为1）
        pscl_wD1 = NEWSUID.iloc[1:, 22].copy()  # 第23列索引为22

        # print(f"原始数据形状: {df.shape}")
        # print(f"转换前数据样例: {pscl_wD1.head(10).tolist()}")

        # 多重替换：将类别 C M F V Z - 设置为 1 2 3 4 5 0
        # 使用replace方法进行批量替换
        replacement_dict = {
            'M': '2',
            'F': '3',
            'C': '1',
            '-': '0',
            'V': '4',
            'Z': '5'
        }

        # 应用替换
        pscl_wD1 = pscl_wD1.replace(replacement_dict)

        # 转换为数值数组，无法转换的设为NaN
        pscl_wD1 = pd.to_numeric(pscl_wD1, errors='coerce')

        # 提取第一列数据（索引为0），从第2行开始
        NEWSUID_wD1 = NEWSUID.iloc[1:, 0]

        # 数值数据（从第2行开始）
        wD1 = df.iloc[1:, :].values

        # print("数据转换完成！")
        # print(f"转换后数据统计:")
        # print(f"  有效值数量: {pscl_wD1.notna().sum()}")
        # print(f"  缺失值数量: {pscl_wD1.isna().sum()}")
        # print(f"  唯一值: {pscl_wD1.dropna().unique()}")

        return wD1, NEWSUID.values, pscl_wD1, NEWSUID_wD1

    except FileNotFoundError:
        print(f"错误：找不到文件 {file_path}")
        return None, None, None, None
    except Exception as e:
        print(f"处理文件时发生错误：{e}")
        return None, None, None, None


class SoilDataProcessor:
    def __init__(self, wise30, CODE, NEWSUID_wD1, wD1, wD2, wD3, wD4, wD5, pscl_wD1, pscl_wD2, pscl_wD3, pscl_wD4,
                 pscl_wD5):
        """
        初始化土壤数据处理器

        参数:
        wise30: wise30数据数组
        CODE: 代码数组
        NEWSUID_wD1: NEWSUID_wD1数据
        wD1-wD5: 不同深度的土壤数据
        pscl_wD1-pscl_wD5: 土壤质地数据
        """
        self.wise30 = wise30
        self.CODE = CODE
        self.NEWSUID_wD1 = NEWSUID_wD1
        self.wD1 = wD1
        self.wD2 = wD2
        self.wD3 = wD3
        self.wD4 = wD4
        self.wD5 = wD5
        self.pscl_wD1 = pscl_wD1
        self.pscl_wD2 = pscl_wD2
        self.pscl_wD3 = pscl_wD3
        self.pscl_wD4 = pscl_wD4
        self.pscl_wD5 = pscl_wD5

    def generate_suid(self, NEWSUID, CODEname):
        """
        根据NEWSUID和CODE生成SUID索引

        参数:
        NEWSUID: 原始SUID值
        CODEname: 代码名称

        返回:
        SUID: 生成的完整SUID
        """
        ling = len(str(NEWSUID[0]))

        if ling == 1:
            SUID = f"WD{CODEname}000000{NEWSUID[0]}"
        elif ling == 2:
            SUID = f"WD{CODEname}00000{NEWSUID[0]}"
        elif ling == 3:
            SUID = f"WD{CODEname}0000{NEWSUID[0]}"
        elif ling == 4:
            SUID = f"WD{CODEname}000{NEWSUID[0]}"
        elif ling == 5:
            SUID = f"WD{CODEname}00{NEWSUID[0]}"
        else:
            SUID = f"WD{CODEname}{NEWSUID[0]}"

        return SUID

    def process_soil_data(self, param, bdgis_value):
        """
        处理土壤数据的主函数

        参数:
        param: 参数数组
        bdgis_value: bdgis值数组

        返回:
        bd_value: 处理后的土壤数据矩阵
        """
        # 初始化结果矩阵
        num_points = param.shape[0]
        bd_value = np.zeros((num_points, 50))

        processed_count = 0
        skipped_count = 0

        for i in range(num_points):
            NEWSUID = bdgis_value[i]

            # 如果为0，就是空值，跳出
            if NEWSUID == 0:
                skipped_count += 1
                continue

            try:
                # 搜索在第几行
                row_indices = np.where(self.wise30[:, 0] == NEWSUID)[0]
                if len(row_indices) == 0:
                    print(f"警告: 未找到NEWSUID {NEWSUID} 在wise30中")
                    continue

                row = row_indices[0]  # 取第一个匹配的行

                # 取出对应的code
                CODEname = str(round(self.CODE[row+1])) #CODE 的索引是从1开始的

                # 生成NEWSUID索引
                SUID = self.generate_suid(NEWSUID, CODEname)
                # num_str = str(NEWSUID[0])
                # ling = len(num_str)
                # # 根据数字长度生成不同格式的SUID
                # if ling == 1:
                #     SUID = 'WD' + str(CODEname) + '000000' + num_str
                # elif ling == 2:
                #     SUID = 'WD' + str(CODEname) + '00000' + num_str
                # elif ling == 3:
                #     SUID = 'WD' + str(CODEname) + '0000' + num_str
                # elif ling == 4:
                #     SUID = 'WD' + str(CODEname) + '000' + num_str
                # elif ling == 5:
                #     SUID = 'WD' + str(CODEname) + '00' + num_str
                # else:
                #     # 对于长度超过5的情况，直接拼接
                #     SUID = 'WD' + str(CODEname) + num_str

                # 取出容重值
                suid_row_indices = np.where(self.NEWSUID_wD1 == SUID)[0]
                if len(suid_row_indices) == 0:
                    print(f"警告: 未找到SUID {SUID} 在NEWSUID_wD1中")
                    continue

                suid_row = suid_row_indices[0]

                # Sand SDTO 16
                bd_value[i, 0] = self.wD1[suid_row, 16]  # 列索引从0开始
                bd_value[i, 10] = self.wD2[suid_row, 16]
                bd_value[i, 20] = self.wD3[suid_row, 16]
                bd_value[i, 30] = self.wD4[suid_row, 16]
                bd_value[i, 40] = self.wD5[suid_row, 16]

                # Silt STPC 18
                bd_value[i, 1] = self.wD1[suid_row, 18]
                bd_value[i, 11] = self.wD2[suid_row, 18]
                bd_value[i, 21] = self.wD3[suid_row, 18]
                bd_value[i, 31] = self.wD4[suid_row, 18]
                bd_value[i, 41] = self.wD5[suid_row, 18]

                # Clay CLPC 20
                bd_value[i, 2] = self.wD1[suid_row, 20]
                bd_value[i, 12] = self.wD2[suid_row, 20]
                bd_value[i, 22] = self.wD3[suid_row, 20]
                bd_value[i, 32] = self.wD4[suid_row, 20]
                bd_value[i, 42] = self.wD5[suid_row, 20]

                # texture PSCL
                bd_value[i, 3] = self.pscl_wD1[suid_row]
                bd_value[i, 13] = self.pscl_wD2[suid_row]
                bd_value[i, 23] = self.pscl_wD3[suid_row]
                bd_value[i, 33] = self.pscl_wD4[suid_row]
                bd_value[i, 43] = self.pscl_wD5[suid_row]

                # BD BULK 23
                bd_value[i, 4] = self.wD1[suid_row, 23]
                bd_value[i, 14] = self.wD2[suid_row, 23]
                bd_value[i, 24] = self.wD3[suid_row, 23]
                bd_value[i, 34] = self.wD4[suid_row, 23]
                bd_value[i, 44] = self.wD5[suid_row, 23]

                # SOC_gkg ORGC 27
                bd_value[i, 5] = self.wD1[suid_row, 27]
                bd_value[i, 15] = self.wD2[suid_row, 27]
                bd_value[i, 25] = self.wD3[suid_row, 27]
                bd_value[i, 35] = self.wD4[suid_row, 27]
                bd_value[i, 45] = self.wD5[suid_row, 27]

                # TN_gkg TOTN 29
                bd_value[i, 6] = self.wD1[suid_row, 29]
                bd_value[i, 16] = self.wD2[suid_row, 29]
                bd_value[i, 26] = self.wD3[suid_row, 29]
                bd_value[i, 36] = self.wD4[suid_row, 29]
                bd_value[i, 46] = self.wD5[suid_row, 29]

                # CN CNrt 31
                bd_value[i, 7] = self.wD1[suid_row, 31]
                bd_value[i, 17] = self.wD2[suid_row, 31]
                bd_value[i, 27] = self.wD3[suid_row, 31]
                bd_value[i, 37] = self.wD4[suid_row, 31]
                bd_value[i, 47] = self.wD5[suid_row, 31]

                # PH PHAQ 33
                bd_value[i, 8] = self.wD1[suid_row, 33]
                bd_value[i, 18] = self.wD2[suid_row, 33]
                bd_value[i, 28] = self.wD3[suid_row, 33]
                bd_value[i, 38] = self.wD4[suid_row, 33]
                bd_value[i, 48] = self.wD5[suid_row, 33]

                # CEC ECEC 37
                bd_value[i, 9] = self.wD1[suid_row, 37]
                bd_value[i, 19] = self.wD2[suid_row, 37]
                bd_value[i, 29] = self.wD3[suid_row, 37]
                bd_value[i, 39] = self.wD4[suid_row, 37]
                bd_value[i, 49] = self.wD5[suid_row, 37]

                processed_count += 1

            except Exception as e:
                print(f"处理第{i}个点时发生错误: {e}")
                continue

        # print(f"处理完成: 成功处理 {processed_count} 个点, 跳过 {skipped_count} 个空值点")
        return bd_value


def environment_predictor(envi_SSP, positions, loaded_model):
    """
    环境数据预测函数

    参数:
    envi_SSP126_2140: 环境数据数组
    positions_kbd_0_30_83: 需要删除的列位置列表
    loaded_model_kbd_0_30_83: 训练好的预测模型

    返回:
    train_pred: 预测结果
    """
    # 合并指定列
    envi = np.hstack([
        envi_SSP[:, 2:4],
        envi_bb[:, 2:5],
        envi_SSP[:, 4:6],
        envi_bb[:, 5:],
        envi_SSP[:, 6].reshape(-1, 1)
    ])

    # 创建掩码去除含有特定值的行
    mask = ~((envi_SSP[:, 0] == 0) & (envi_SSP[:, 1] == 0))

    mask = mask & ~np.any(np.isnan(envi_SSP), axis=1)

    # 应用掩码
    envi = envi[mask].copy()
    print(envi.shape)
    # 删除不重要的变量列
    env_ys = np.delete(envi, positions, axis=1)

    # 使用模型进行预测
    train_pred = loaded_model.predict(env_ys)

    return np.hstack([envi_SSP[mask, 0:2],train_pred.reshape(-1, 1)])


def replace_columns(envi, new_ENVI_hist, id):
    if id < 1 or id > 5:
        raise ValueError("id必须在1到5之间")

    # 定义列映射关系
    column_map = {
        1: (3, 4, 5, 6),
        2: (2, 4, 5, 6),
        3: (2, 3, 5, 6),
        4: (2, 3, 4, 6),
        5: (2, 3, 4, 5)
    }

    # 获取目标列索引
    target_cols = column_map[id]

    # 替换对应列
    for col in target_cols:
        envi[:, col] = new_ENVI_hist[:, col]

    return envi


if __name__ == '__main__':
    inDir = r'F:\Data\param_mat'

    # 第3步预测
    r2 = pd.read_csv(r'F:\Data\test-final-results.csv', header=0, index_col=False)
    # 分割第一列的值，以_为分隔符
    r2 = r2.values

    aa = r2[0:472, 0]
    aa = pd.DataFrame(aa, columns=['Y_name'])
    aa['Y_name_split'] = aa['Y_name'].str.split('_')
    df_exploded = aa['Y_name_split'].apply(pd.Series).add_prefix('part_')
    df_exploded['Combined'] = df_exploded.apply(lambda row: '_'.join(
        [str(row[5]), str(row[6] if pd.notna(row[6]) else ''), str(row[7] if pd.notna(row[7]) else '')]), axis=1)
    df_exploded['Combined'] = df_exploded['Combined'].apply(lambda x: x[:-2] if x.endswith('_') else x)
    df_exploded = df_exploded.values
    name = df_exploded[:, 8]

    aa = r2[472:, 0]
    aa = pd.DataFrame(aa, columns=['Y_name'])
    aa['Y_name_split'] = aa['Y_name'].str.split('_')
    df_exploded = aa['Y_name_split'].apply(pd.Series).add_prefix('part_')
    df_exploded['Combined'] = df_exploded.apply(lambda row: '_'.join(
        [str(row[2]), str(row[3] if pd.notna(row[3]) else ''), str(row[4] if pd.notna(row[4]) else '')]), axis=1)
    df_exploded['Combined'] = df_exploded['Combined'].apply(lambda x: x[:-2] if x.endswith('_') else x)
    df_exploded = df_exploded.values
    cue = df_exploded[:, 5]

    name2 = np.concatenate((name, cue)).reshape(9, 59).T

    env_name_ys = ['MAT', 'MAP', 'LandCover', 'climate', 'elev', 'ET', 'AI',
                   'TP_0_10', 'TP_10_20', 'TP_20_30', 'TP_30_100',
                   'Sand1', 'Silt1', 'Clay1', 'texture1', 'BD1', 'SOC1', 'TN1', 'CN1', 'PH1', 'CEC1',
                   'Sand2', 'Silt2', 'Clay2', 'texture2', 'BD2', 'SOC2', 'TN2', 'CN2', 'PH2', 'CEC2',
                   'Sand3', 'Silt3', 'Clay3', 'texture3', 'BD3', 'SOC3', 'TN3', 'CN3', 'PH3', 'CEC3',
                   'Sand4', 'Silt4', 'Clay4', 'texture4', 'BD4', 'SOC4', 'TN4', 'CN4', 'PH4', 'CEC4',
                   'Sand5', 'Silt5', 'Clay5',  'texture5', 'BD5', 'SOC5', 'TN5', 'CN5', 'PH5', 'CEC5',
                   'SR', 'Npp']
    param_name = ['kb',  'kl', 'kp', 'kq', 'CUE']
    # 去掉因素个数
    de_fun = [51, 54, 46, 48, 57, 53, 38, 41, 54]
    ii=0
    qc = de_fun[ii]
    name = param_name[ii]
    # 去掉因素位置索引
    positions_kbd_0_30_83 = [env_name_ys.index(elem) for elem in name2[1:de_fun[ii] + 1, ii]]
    # 加载模型进行预测
    f = open(os.path.join(inDir, 'RF_' + name + '_' + f"{qc}" + '.pkl'), 'rb')
    loaded_model_kbd_0_30_83 = pickle.load(f)

    ii=2
    qc = de_fun[ii]
    name = param_name[ii]
    # 去掉因素位置索引
    positions_kl_0_30_83 = [env_name_ys.index(elem) for elem in name2[1:de_fun[ii] + 1, ii]]
    # 加载模型进行预测
    f = open(os.path.join(inDir, 'RF_' + name + '_' + f"{qc}" + '.pkl'), 'rb')
    loaded_model_kl_0_30_83 = pickle.load(f)

    ii=4
    qc = de_fun[ii]
    name = param_name[ii]
    # 去掉因素位置索引
    positions_kp_0_30_83 = [env_name_ys.index(elem) for elem in name2[1:de_fun[ii] + 1, ii]]
    # 加载模型进行预测
    f = open(os.path.join(inDir, 'RF_' + name + '_' + f"{qc}" + '.pkl'), 'rb')
    loaded_model_kp_0_30_83 = pickle.load(f)

    ii=6
    qc = de_fun[ii]
    name = param_name[ii]
    # 去掉因素位置索引
    positions_kq_0_30_83 = [env_name_ys.index(elem) for elem in name2[1:de_fun[ii] + 1, ii]]
    # 加载模型进行预测
    f = open(os.path.join(inDir, 'RF_' + name + '_' + f"{qc}" + '.pkl'), 'rb')
    loaded_model_kq_0_30_83 = pickle.load(f)

    ii=8
    qc = de_fun[ii]
    name = param_name[ii]
    # 去掉因素位置索引
    positions_CUE = [env_name_ys.index(elem) for elem in name2[1:de_fun[ii] + 1, ii]]
    # 加载模型进行预测
    f = open(os.path.join(inDir, 'RF_' + name + '_' + f"{qc}" + '.pkl'), 'rb')
    loaded_model_CUE = pickle.load(f)

    # 读取数据
    envi_bb = loadmat(r'F:\Data\param_mat\没用SSP变化的环境值.mat')['envi_bb']
    envi_SSP585_2140 = loadmat(r'F:\Data\param_mat\SSP585_2140的环境值.mat')['envi_SSP585_2140']
    envi_SSP585_4160 = loadmat(r'F:\Data\param_mat\SSP585_4160的环境值.mat')['envi_SSP585_4160']
    envi_SSP585_6180 = loadmat(r'F:\Data\param_mat\SSP585_6180的环境值.mat')['envi_SSP585_6180']
    envi_SSP585_8100 = loadmat(r'F:\Data\param_mat\SSP585_8100的环境值.mat')['envi_SSP585_8100']

    # 第3步所有变化下的参数值=====
    # 预测
    #==================================
    temp = environment_predictor(envi_SSP585_2140, positions_kbd_0_30_83, loaded_model_kbd_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kbd_0_30_83_SSP585_2140.mat',{
              'kbd_0_30_83_SSP585_2140': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_4160, positions_kbd_0_30_83, loaded_model_kbd_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kbd_0_30_83_SSP585_4160.mat',{
              'kbd_0_30_83_SSP585_4160': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_6180, positions_kbd_0_30_83, loaded_model_kbd_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kbd_0_30_83_SSP585_6180.mat',{
              'kbd_0_30_83_SSP585_6180': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_8100, positions_kbd_0_30_83, loaded_model_kbd_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kbd_0_30_83_SSP585_8100.mat',{
              'kbd_0_30_83_SSP585_8100': temp}, do_compression=False)


    #==================================
    temp = environment_predictor(envi_SSP585_2140, positions_kl_0_30_83, loaded_model_kl_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kl_0_30_83_SSP585_2140.mat',{
              'kl_0_30_83_SSP585_2140': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_4160, positions_kl_0_30_83, loaded_model_kl_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kl_0_30_83_SSP585_4160.mat',{
              'kl_0_30_83_SSP585_4160': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_6180, positions_kl_0_30_83, loaded_model_kl_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kl_0_30_83_SSP585_6180.mat',{
              'kl_0_30_83_SSP585_6180': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_8100, positions_kl_0_30_83, loaded_model_kl_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kl_0_30_83_SSP585_8100.mat',{
              'kl_0_30_83_SSP585_8100': temp}, do_compression=False)


    #==================================
    temp = environment_predictor(envi_SSP585_2140, positions_kp_0_30_83, loaded_model_kp_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kp_0_30_83_SSP585_2140.mat',{
              'kp_0_30_83_SSP585_2140': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_4160, positions_kp_0_30_83, loaded_model_kp_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kp_0_30_83_SSP585_4160.mat',{
              'kp_0_30_83_SSP585_4160': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_6180, positions_kp_0_30_83, loaded_model_kp_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kp_0_30_83_SSP585_6180.mat',{
              'kp_0_30_83_SSP585_6180': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_8100, positions_kp_0_30_83, loaded_model_kp_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kp_0_30_83_SSP585_8100.mat',{
              'kp_0_30_83_SSP585_8100': temp}, do_compression=False)

    #==================================
    temp = environment_predictor(envi_SSP585_2140, positions_kq_0_30_83, loaded_model_kq_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kq_0_30_83_SSP585_2140.mat',{
              'kq_0_30_83_SSP585_2140': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_4160, positions_kq_0_30_83, loaded_model_kq_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kq_0_30_83_SSP585_4160.mat',{
              'kq_0_30_83_SSP585_4160': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_6180, positions_kq_0_30_83, loaded_model_kq_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kq_0_30_83_SSP585_6180.mat',{
              'kq_0_30_83_SSP585_6180': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_8100, positions_kq_0_30_83, loaded_model_kq_0_30_83)
    savemat(r'F:\Data\param_mat\Global_kq_0_30_83_SSP585_8100.mat',{
              'kq_0_30_83_SSP585_8100': temp}, do_compression=False)

    #==================================
    temp = environment_predictor(envi_SSP585_2140, positions_CUE, loaded_model_CUE)
    savemat(r'F:\Data\param_mat\Global_CUE_SSP585_2140.mat',{
              'CUE_SSP585_2140': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_4160, positions_CUE, loaded_model_CUE)
    savemat(r'F:\Data\param_mat\Global_CUE_SSP585_4160.mat',{
              'CUE_SSP585_4160': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_6180, positions_CUE, loaded_model_CUE)
    savemat(r'F:\Data\param_mat\Global_CUE_SSP585_6180.mat',{
              'CUE_SSP585_6180': temp}, do_compression=False)
    temp = environment_predictor(envi_SSP585_8100, positions_CUE, loaded_model_CUE)
    savemat(r'F:\Data\param_mat\Global_CUE_SSP585_8100.mat',{
              'CUE_SSP585_8100': temp}, do_compression=False)



    # 第2步：
    # 读取数据
    # meanET0_SSP = loadmat(r'F:\gaez-v5-data\未来情景\meanET0_SSP126_2140.mat')['meanET0_SSP126_2140']
    # # meanET0_SSP = loadmat(r'F:\gaez-v5-data\未来情景\meanET0_SSP370_2140.mat')['meanET0_SSP370_2140']
    # # meanET0_SSP = loadmat(r'F:\gaez-v5-data\未来情景\meanET0_SSP585_2140.mat')['meanET0_SSP585_2140']
    # # meanET0_SSP = loadmat(r'F:\gaez-v5-data\未来情景\meanET0_SSP126_4160.mat')['meanET0_SSP126_4160']
    # # meanET0_SSP = loadmat(r'F:\gaez-v5-data\未来情景\meanET0_SSP370_4160.mat')['meanET0_SSP370_4160']
    # # meanET0_SSP = loadmat(r'F:\gaez-v5-data\未来情景\meanET0_SSP585_4160.mat')['meanET0_SSP585_4160']
    # # meanET0_SSP = loadmat(r'F:\gaez-v5-data\未来情景\meanET0_SSP126_6180.mat')['meanET0_SSP126_6180']
    # # meanET0_SSP = loadmat(r'F:\gaez-v5-data\未来情景\meanET0_SSP370_6180.mat')['meanET0_SSP370_6180']
    # # meanET0_SSP = loadmat(r'F:\gaez-v5-data\未来情景\meanET0_SSP585_6180.mat')['meanET0_SSP585_6180']
    # # meanET0_SSP = loadmat(r'F:\gaez-v5-data\未来情景\meanET0_SSP126_8100.mat')['meanET0_SSP126_8100']
    # # meanET0_SSP = loadmat(r'F:\gaez-v5-data\未来情景\meanET0_SSP370_8100.mat')['meanET0_SSP370_8100']
    # # meanET0_SSP = loadmat(r'F:\gaez-v5-data\未来情景\meanET0_SSP585_8100.mat')['meanET0_SSP585_8100']
    #
    # meanMAP_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAP_SSP126_2140.mat')['meanMAP_SSP126_2140']
    # # meanMAP_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAP_SSP370_2140.mat')['meanMAP_SSP370_2140']
    # # meanMAP_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAP_SSP585_2140.mat')['meanMAP_SSP585_2140']
    # # meanMAP_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAP_SSP126_4160.mat')['meanMAP_SSP126_4160']
    # # meanMAP_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAP_SSP370_4160.mat')['meanMAP_SSP370_4160']
    # # meanMAP_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAP_SSP585_4160.mat')['meanMAP_SSP585_4160']
    # # meanMAP_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAP_SSP126_6180.mat')['meanMAP_SSP126_6180']
    # # meanMAP_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAP_SSP370_6180.mat')['meanMAP_SSP370_6180']
    # # meanMAP_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAP_SSP585_6180.mat')['meanMAP_SSP585_6180']
    # # meanMAP_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAP_SSP126_8100.mat')['meanMAP_SSP126_8100']
    # # meanMAP_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAP_SSP370_8100.mat')['meanMAP_SSP370_8100']
    # # meanMAP_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAP_SSP585_8100.mat')['meanMAP_SSP585_8100']
    #
    # meanMAT_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAT_SSP126_2140.mat')['meanMAT_SSP126_2140']
    # # meanMAT_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAT_SSP370_2140.mat')['meanMAT_SSP370_2140']
    # # meanMAT_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAT_SSP585_2140.mat')['meanMAT_SSP585_2140']
    # # meanMAT_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAT_SSP126_4160.mat')['meanMAT_SSP126_4160']
    # # meanMAT_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAT_SSP370_4160.mat')['meanMAT_SSP370_4160']
    # # meanMAT_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAT_SSP585_4160.mat')['meanMAT_SSP585_4160']
    # # meanMAT_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAT_SSP126_6180.mat')['meanMAT_SSP126_6180']
    # # meanMAT_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAT_SSP370_6180.mat')['meanMAT_SSP370_6180']
    # # meanMAT_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAT_SSP585_6180.mat')['meanMAT_SSP585_6180']
    # # meanMAT_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAT_SSP126_8100.mat')['meanMAT_SSP126_8100']
    # # meanMAT_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAT_SSP370_8100.mat')['meanMAT_SSP370_8100']
    # # meanMAT_SSP = loadmat(r'H:\数据库\温度降水数据\WorldClim 未来情景\meanMAT_SSP585_8100.mat')['meanMAT_SSP585_8100']
    #
    # calc_meanAI_SSP = loadmat(r'F:\干旱指数\calc_meanAI_SSP126_2140.mat')['calc_meanAI_SSP126_2140']
    # # calc_meanAI_SSP = loadmat(r'F:\干旱指数\calc_meanAI_SSP370_2140.mat')['calc_meanAI_SSP370_2140']
    # # calc_meanAI_SSP = loadmat(r'F:\干旱指数\calc_meanAI_SSP585_2140.mat')['calc_meanAI_SSP585_2140']
    # # calc_meanAI_SSP = loadmat(r'F:\干旱指数\calc_meanAI_SSP126_4160.mat')['calc_meanAI_SSP126_4160']
    # # calc_meanAI_SSP = loadmat(r'F:\干旱指数\calc_meanAI_SSP370_4160.mat')['calc_meanAI_SSP370_4160']
    # # calc_meanAI_SSP = loadmat(r'F:\干旱指数\calc_meanAI_SSP585_4160.mat')['calc_meanAI_SSP585_4160']
    # # calc_meanAI_SSP = loadmat(r'F:\干旱指数\calc_meanAI_SSP126_6180.mat')['calc_meanAI_SSP126_6180']
    # # calc_meanAI_SSP = loadmat(r'F:\干旱指数\calc_meanAI_SSP370_6180.mat')['calc_meanAI_SSP370_6180']
    # # calc_meanAI_SSP = loadmat(r'F:\干旱指数\calc_meanAI_SSP585_6180.mat')['calc_meanAI_SSP585_6180']
    # # calc_meanAI_SSP = loadmat(r'F:\干旱指数\calc_meanAI_SSP126_8100.mat')['calc_meanAI_SSP126_8100']
    # # calc_meanAI_SSP = loadmat(r'F:\干旱指数\calc_meanAI_SSP370_8100.mat')['calc_meanAI_SSP370_8100']
    # # calc_meanAI_SSP = loadmat(r'F:\干旱指数\calc_meanAI_SSP585_8100.mat')['calc_meanAI_SSP585_8100']
    #
    # meanNPP_SSP = loadmat(r'I:\未来场景NPP\全球多模式平均\meanNPP_SSP126_2140.mat')['meanNPP_SSP126_2140']
    # # meanNPP_SSP = loadmat(r'I:\未来场景NPP\全球多模式平均\meanNPP_SSP370_2140.mat')['meanNPP_SSP370_2140']
    # # meanNPP_SSP = loadmat(r'I:\未来场景NPP\全球多模式平均\meanNPP_SSP585_2140.mat')['meanNPP_SSP585_2140']
    # # meanNPP_SSP = loadmat(r'I:\未来场景NPP\全球多模式平均\meanNPP_SSP126_4160.mat')['meanNPP_SSP126_4160']
    # # meanNPP_SSP = loadmat(r'I:\未来场景NPP\全球多模式平均\meanNPP_SSP370_4160.mat')['meanNPP_SSP370_4160']
    # # meanNPP_SSP = loadmat(r'I:\未来场景NPP\全球多模式平均\meanNPP_SSP585_4160.mat')['meanNPP_SSP585_4160']
    # # meanNPP_SSP = loadmat(r'I:\未来场景NPP\全球多模式平均\meanNPP_SSP126_6180.mat')['meanNPP_SSP126_6180']
    # # meanNPP_SSP = loadmat(r'I:\未来场景NPP\全球多模式平均\meanNPP_SSP370_6180.mat')['meanNPP_SSP370_6180']
    # # meanNPP_SSP = loadmat(r'I:\未来场景NPP\全球多模式平均\meanNPP_SSP585_6180.mat')['meanNPP_SSP585_6180']
    # # meanNPP_SSP = loadmat(r'I:\未来场景NPP\全球多模式平均\meanNPP_SSP126_8100.mat')['meanNPP_SSP126_8100']
    # # meanNPP_SSP = loadmat(r'I:\未来场景NPP\全球多模式平均\meanNPP_SSP370_8100.mat')['meanNPP_SSP370_8100']
    # # meanNPP_SSP = loadmat(r'I:\未来场景NPP\全球多模式平均\meanNPP_SSP585_8100.mat')['meanNPP_SSP585_8100']

    # # 读取最高分辨率的地理信息
    # dataset = gdal.Open(r"F:\黄土高原\参考蒸散量ET0数据\gaez-v5-data\temp.tif")
    # depth1 = dataset.GetRasterBand(1).ReadAsArray()
    # # 栅格矩阵的列数
    # gc_width = dataset.RasterXSize
    # # 栅格矩阵的行数
    # gc_height = dataset.RasterYSize
    # gc_extend = dataset.GetGeoTransform()
    # # 地图投影信息
    # gc_proj = dataset.GetProjection()
    #
    # gc_pcs = osr.SpatialReference()  # 建立了一个空间参考
    # # dataset.GetProjection()函数是获取GDAL打开的数据集的投影信息返回值是一个WKT字符串
    # # ImportFromWkt()则可以根据WKT字符串投影信息来创建投影坐标系相关的信息（包括地理坐标系、基准面、投影方法、分辨率等）
    # gc_pcs.ImportFromWkt(dataset.GetProjection())
    # # pcs.CloneGeogCS()可以根据投影信息来创建地理坐标系，要知道先有了地理坐标系，而后才能创建投影坐标系，因此，根据投影坐标系很容易获得地理坐标系相关信息。
    # gc_gcs = gc_pcs.CloneGeogCS()
    # del dataset

    # # 读取对应位置的其他环境值
    # MATMAP_dataset = gdal.Open(r'H:\数据库\温度降水数据\WorldClim 未来情景\wc2.1_10m_bioc_FIO-ESM-2-0_ssp585_2081-2100.tif')
    # MATMAP_extend = MATMAP_dataset.GetGeoTransform()
    # NPP_dataset = gdal.Open(r'I:\未来场景NPP\全球多模式平均\模板.tif')
    # NPP_extend = NPP_dataset.GetGeoTransform()
    # # # 第一遍需要计算==========================================
    # # LandCover_dataset = gdal.Open(r'H:\数据库\ESA_CCI_LandCoverData\ESACCI-LC-L4-LCCS-Map-300m-P1Y-2015-v2.0.7.tif')
    # # LandCover_extend = LandCover_dataset.GetGeoTransform()
    # # climate_dataset = gdal.Open(r'H:\数据库\气候类型数据\koppen_geiger_tif\1991_2020\koppen_geiger_0p00833333.tif')
    # # climate_extend = climate_dataset.GetGeoTransform()
    # # elev_dataset = gdal.Open(r'F:\高程数据\wc2.1_30s_elev\wc2.1_30s_elev.tif')
    # # elev_extend = elev_dataset.GetGeoTransform()
    # # TP_0_10_dataset = gdal.Open(r'H:\数据库\土壤总磷\stp.0-10cm.tif')
    # # TP_0_10_extend = TP_0_10_dataset.GetGeoTransform()
    # # TP_10_20_dataset = gdal.Open(r'H:\数据库\土壤总磷\stp.10-20cm.tif')
    # # TP_10_20_extend = TP_10_20_dataset.GetGeoTransform()
    # # TP_20_30_dataset = gdal.Open(r'H:\数据库\土壤总磷\stp.20-30cm.tif')
    # # TP_20_30_extend = TP_20_30_dataset.GetGeoTransform()
    # # TP_30_100_dataset = gdal.Open(r'H:\数据库\土壤总磷\stp.30-100cm.tif')
    # # TP_30_100_extend = TP_30_100_dataset.GetGeoTransform()
    # # wise_dataset = gdal.Open(r'F:\wise30sec_fin.tif')
    # # wise_extend = wise_dataset.GetGeoTransform()
    # # wise30, _, CODE = process_excel_data(r'F:\Google下载\wise_30sec_v1\wise_30sec_v1\导出实验\wise30sec_fin.xlsx', 'wise30sec_fin')
    # # wD1, _, pscl_wD1, NEWSUID_wD1 = read_and_process_excel(r'F:\HW30s_wD1_to_excel.xls', 'HW30s_wD1_to_excel')
    # # wD2, _, pscl_wD2, NEWSUID_wD2 = read_and_process_excel(r'F:\HW30s_wD2_to_excel.xls', 'HW30s_wD2_to_excel')
    # # wD3, _, pscl_wD3, NEWSUID_wD3 = read_and_process_excel(r'F:\HW30s_wD3_to_excel.xls', 'HW30s_wD3_to_excel')
    # # wD4, _, pscl_wD4, NEWSUID_wD4 = read_and_process_excel(r'F:\HW30s_wD4_to_excel.xls', 'HW30s_wD4_to_excel')
    # # wD5, _, pscl_wD5, NEWSUID_wD5 = read_and_process_excel(r'F:\HW30s_wD5_to_excel.xls', 'HW30s_wD5_to_excel')
    # # # 创建处理器实例
    # # processor = SoilDataProcessor(wise30, CODE, NEWSUID_wD1, wD1, wD2, wD3, wD4, wD5, pscl_wD1, pscl_wD2, pscl_wD3, pscl_wD4, pscl_wD5)
    # # SR_dataset = gdal.Open(r'H:\多样性数据\Global Plant Diversity\SR_Ensemble_interpolated.tif')
    # # SR_extend = SR_dataset.GetGeoTransform()
    # # # 第一遍需要计算==========================================
    #
    # 第二遍之后计算的过程==========================================
    # 第一遍就算好的不变的环境数据，不用再算了
    # temp = loadmat(
    #     r'H:\数据库\未来情景的预测值\SSP585_8100的环境值.mat')[
    #     'envi_SSP585_8100']
    # # 环境数组
    # outdata_envi_bh = np.zeros((temp.shape[0], 5+2), dtype=np.float32)  # 5个SSP的变量
    # for idh in range(temp.shape[0]):
    #     print('idh:', idh)
    #     hh = int(temp[idh, 0])
    #     vv = int(temp[idh, 1])
    #     if np.isnan(calc_meanAI_SSP[hh, vv]):
    #         continue
    #     if meanET0_SSP[hh, vv] == -9:
    #         continue
    #     lon, lat = rowcol_to_lonlat(gc_extend, hh, vv) # 输出的是像元左上角点的坐标
    #     # 通过经纬度获取其他数据的行列号
    #     MATMAP_row, MATMAP_col = lonlat_to_rowcol(MATMAP_extend, lon, lat)
    #     NPP_row, NPP_col = lonlat_to_rowcol(NPP_extend, lon, lat)
    #     if lon < 0:
    #         NPP_row, NPP_col = lonlat_to_rowcol(NPP_extend, lon + 360, lat)
    #     meanMAT_SSP_value = meanMAT_SSP[MATMAP_row, MATMAP_col]
    #     if np.isnan(meanMAT_SSP_value):
    #         continue
    #     meanMAP_SSP_value = meanMAP_SSP[MATMAP_row, MATMAP_col]
    #     if np.isnan(meanMAP_SSP_value):
    #         continue
    #     calc_meanAI_SSP_value = calc_meanAI_SSP[hh, vv]
    #     meanNPP_SSP_value = meanNPP_SSP[NPP_row, NPP_col]
    #     if np.isnan(meanNPP_SSP_value):
    #         continue
    #     meanET0_SSP_value = meanET0_SSP[hh, vv]
    #
    #     # 合并数据
    #     outdata_envi_bh[idh, 0:2] = [hh, vv]
    #     outdata_envi_bh[idh, 2:] = np.column_stack([meanMAT_SSP_value, meanMAP_SSP_value, meanET0_SSP_value,
    #                                                 calc_meanAI_SSP_value, meanNPP_SSP_value])

    # savemat(r'H:\数据库\未来情景的预测值\SSP126_2140的环境值.mat',{
    #     'envi_SSP126_2140': outdata_envi_bh}, do_compression=False)
    # # savemat(r'H:\数据库\未来情景的预测值\SSP370_2140的环境值.mat',{
    # #     'envi_SSP370_2140': outdata_envi_bh}, do_compression=False)
    # # savemat(r'H:\数据库\未来情景的预测值\SSP585_2140的环境值.mat',{
    # #     'envi_SSP585_2140': outdata_envi_bh}, do_compression=False)
    # # savemat(r'H:\数据库\未来情景的预测值\SSP126_4160的环境值.mat',{
    # #     'envi_SSP126_4160': outdata_envi_bh}, do_compression=False)
    # # savemat(r'H:\数据库\未来情景的预测值\SSP370_4160的环境值.mat',{
    # #     'envi_SSP370_4160': outdata_envi_bh}, do_compression=False)
    # # savemat(r'H:\数据库\未来情景的预测值\SSP585_4160的环境值.mat',{
    # #     'envi_SSP585_4160': outdata_envi_bh}, do_compression=False)
    # # savemat(r'H:\数据库\未来情景的预测值\SSP126_6180的环境值.mat',{
    # #     'envi_SSP126_6180': outdata_envi_bh}, do_compression=False)
    # # savemat(r'H:\数据库\未来情景的预测值\SSP370_6180的环境值.mat',{
    # #     'envi_SSP370_6180': outdata_envi_bh}, do_compression=False)
    # # savemat(r'H:\数据库\未来情景的预测值\SSP585_6180的环境值.mat',{
    # #     'envi_SSP585_6180': outdata_envi_bh}, do_compression=False)
    # # savemat(r'H:\数据库\未来情景的预测值\SSP126_8100的环境值.mat',{
    # #     'envi_SSP126_8100': outdata_envi_bh}, do_compression=False)
    # # savemat(r'H:\数据库\未来情景的预测值\SSP370_8100的环境值.mat',{
    # #     'envi_SSP370_8100': outdata_envi_bh}, do_compression=False)
    # # savemat(r'H:\数据库\未来情景的预测值\SSP585_8100的环境值.mat',{
    # #     'envi_SSP585_8100': outdata_envi_bh}, do_compression=False)



    # # 第1步先：
    # # 第一遍计算的过程==========================================
    # # 环境数组
    # outdata_envi_bb = np.zeros(((1752 - 77) * gc_width, 58+2), dtype=np.float32) # 不变的变量 加两给行列数
    # outdata_envi_bh = np.zeros(((1752 - 77) * gc_width, 5+2), dtype=np.float32)  # 5个SSP的变量
    # idh=0
    # for hh in range(77, 1752): # 77-1752 gc_height 在这范围内不超
    #     print('h:', hh)
    #     for vv in range(gc_width):
    #         # print('hv:', hh,vv)
    #         if np.isnan(calc_meanAI_SSP[hh, vv]):
    #             continue
    #         if meanET0_SSP[hh, vv] == -9:
    #             continue
    #         lon, lat = rowcol_to_lonlat(gc_extend, hh, vv)
    #         # 通过经纬度获取其他数据的行列号
    #         MATMAP_row, MATMAP_col = lonlat_to_rowcol(MATMAP_extend, lon, lat)
    #         NPP_row, NPP_col = lonlat_to_rowcol(NPP_extend, lon, lat)
    #         if  lon < 0:
    #             NPP_row, NPP_col = lonlat_to_rowcol(NPP_extend, lon+360, lat)
    #         if NPP_col > 511:
    #             continue
    #         LandCover_row, LandCover_col = lonlat_to_rowcol(LandCover_extend, lon, lat)
    #         climate_row, climate_col = lonlat_to_rowcol(climate_extend, lon, lat)
    #         elev_row, elev_col = lonlat_to_rowcol(elev_extend, lon, lat)
    #         TP_0_10_row, TP_0_10_col = lonlat_to_rowcol(TP_0_10_extend, lon, lat)
    #         if TP_0_10_col > 719:
    #             continue
    #         # TP_10_20_row, TP_10_20_col = lonlat_to_rowcol(TP_10_20_extend, lon, lat)
    #         # TP_20_30_row, TP_20_30_col = lonlat_to_rowcol(TP_20_30_extend, lon, lat)
    #         # TP_30_100_row, TP_30_100_col = lonlat_to_rowcol(TP_30_100_extend, lon, lat)
    #         wise_row, wise_col = lonlat_to_rowcol(wise_extend, lon, lat)
    #         SR_row, SR_col = lonlat_to_rowcol(SR_extend, lon, lat)
    #
    #         # 读取数据
    #         LandCover_aa = LandCover_dataset.GetRasterBand(1).ReadAsArray(LandCover_col, LandCover_row, 1, 1)  # 210
    #         if LandCover_aa == 210:
    #             continue
    #         climate_aa = climate_dataset.GetRasterBand(1).ReadAsArray(climate_col, climate_row, 1, 1) # 0
    #         if climate_aa == 0:
    #             continue
    #         elev_aa = elev_dataset.GetRasterBand(1).ReadAsArray(elev_col, elev_row, 1, 1) # -32768
    #         if elev_aa == -32768:
    #             continue
    #         TP_0_10_aa = TP_0_10_dataset.GetRasterBand(1).ReadAsArray(TP_0_10_col, TP_0_10_row, 1, 1) # -3.4e+38
    #         if TP_0_10_aa < -99:
    #             continue
    #         TP_10_20_aa = TP_10_20_dataset.GetRasterBand(1).ReadAsArray(TP_0_10_col, TP_0_10_row, 1, 1) # -3.4e+38
    #         if TP_10_20_aa < -99:
    #             continue
    #         TP_20_30_aa = TP_20_30_dataset.GetRasterBand(1).ReadAsArray(TP_0_10_col, TP_0_10_row, 1, 1) # -3.4e+38
    #         if TP_20_30_aa < -99:
    #             continue
    #         TP_30_100_aa = TP_30_100_dataset.GetRasterBand(1).ReadAsArray(TP_0_10_col, TP_0_10_row, 1, 1) # -3.4e+38
    #         if TP_30_100_aa < -99:
    #             continue
    #         wise_aa = wise_dataset.GetRasterBand(1).ReadAsArray(wise_col, wise_row, 1, 1) # 0
    #         if wise_aa == 0:
    #             continue
    #         SR_aa = SR_dataset.GetRasterBand(1).ReadAsArray(SR_col, SR_row, 1, 1) # 65535
    #         if SR_aa == 65535:
    #             continue
    #         # 处理数据
    #         result = processor.process_soil_data(np.array([1]), wise_aa)
    #         result2 = np.delete(result, [9,19,29,39,49], axis=1) # 排除CEC
    #         if np.any(result2 < 0):
    #             continue
    #
    #         meanMAT_SSP_value = meanMAT_SSP[MATMAP_row, MATMAP_col]
    #         if np.isnan(meanMAT_SSP_value):
    #             continue
    #         meanMAP_SSP_value = meanMAP_SSP[MATMAP_row, MATMAP_col]
    #         if np.isnan(meanMAP_SSP_value):
    #             continue
    #         calc_meanAI_SSP_value = calc_meanAI_SSP[hh, vv]
    #         meanNPP_SSP_value = meanNPP_SSP[NPP_row, NPP_col]
    #         if np.isnan(meanNPP_SSP_value):
    #             continue
    #         meanET0_SSP_value = meanET0_SSP[hh, vv]
    #
    #         # 合并数据
    #         # envi = np.column_stack([meanMAT_SSP_value, meanMAP_SSP_value, LandCover_aa, climate_aa, elev_aa,
    #         #         meanET0_SSP_value, calc_meanAI_SSP_value,
    #         #         TP_0_10_aa, TP_10_20_aa, TP_20_30_aa, TP_30_100_aa,result,SR_aa,meanNPP_SSP_value])
    #         outdata_envi_bb[idh, 0:2] = [hh, vv]
    #         outdata_envi_bh[idh, 0:2] = [hh, vv]
    #         outdata_envi_bb[idh, 2:] = np.column_stack([LandCover_aa, climate_aa, elev_aa, TP_0_10_aa, TP_10_20_aa,
    #                                                     TP_20_30_aa, TP_30_100_aa,result,SR_aa])
    #         outdata_envi_bh[idh, 2:] = np.column_stack([meanMAT_SSP_value, meanMAP_SSP_value, meanET0_SSP_value,
    #                                                     calc_meanAI_SSP_value, meanNPP_SSP_value])
    #         idh = idh + 1
    #
    # outdata_envi_bb = outdata_envi_bb[0:idh, :]
    # outdata_envi_bh = outdata_envi_bh[0:idh, :]
    #
    # savemat(r'H:\数据库\未来情景的预测值\没用SSP变化的环境值.mat', {
    #     'envi_bb': outdata_envi_bb}, do_compression = False)
    # savemat(r'H:\数据库\未来情景的预测值\SSP585_8100的环境值.mat',{
    #     'envi_SSP585_8100': outdata_envi_bh}, do_compression=False)
    #
