%% DTS 多温度批量处理脚本 (自适应读取数量 + 2D RBF滤波 + 评分)
% -----------------------------------------------------------------------
% 功能：
% 1. 自动遍历所有指定温度文件夹
% 2. 动态读取文件（最多20组，不足则读取实际数量）
% 3. 执行数据预处理、2D 自适应 RBF 滤波、温度解调
% 4. 计算并输出平滑度和边缘保护得分
% -----------------------------------------------------------------------
clc; clear; close all; % 清除命令窗口、工作空间变量并关闭所有图形窗口

% =======================================================================
% 全局配置与数据准备
% =======================================================================
disp('--- 步骤 0: 初始化与全局设置 ---');

base_path = 'C:\Users\xintong_zhao\Desktop\9.29'; % 实验数据根目录（用户需根据实际情况修改路径）

% 定义所有目标温度组 (根据文件夹名称设置)
TEMP_GROUPS = [80, 70,  60, 50, 40, 30]; % 温度组列表，按降序排列

% 常温参考数据路径 (用于归一化比值 R)
file_ref_s  = fullfile(base_path, '空气中24.7\s_data_1.txt'); % Stokes 参考数据文件路径
file_ref_as = fullfile(base_path, '空气中24.7\as_data_1.txt'); % Anti-Stokes 参考数据文件路径
% 加载参考数据
if ~exist(file_ref_s, 'file') || ~exist(file_ref_as, 'file')
    error('错误：找不到参考数据文件 (空气中24.7)'); % 检查参考文件是否存在，如果不存在则抛出错误
end
s_data_00 = load(file_ref_s); % 加载 Stokes 参考数据
as_data_00 = load(file_ref_as); % 加载 Anti-Stokes 参考数据

% 去直流设置
dc_range = 1:50; % 用于计算直流偏置的范围（光纤前端盲区或稳定区域）
remove_dc = @(data, range) data - mean(data(range)); % 匿名函数：去直流 (DC Offset)，减去指定范围的均值

s_data_00 = remove_dc(s_data_00, dc_range); % 对参考 Stokes 数据去直流
as_data_00 = remove_dc(as_data_00, dc_range); % 对参考 Anti-Stokes 数据去直流

% 去色散索引 (Stokes) - 移除色散引起的特定点，或用于统一数据长度
indicesToKeep = setdiff(1:length(s_data_00), 1000:1000:length(s_data_00)); % 排除每1000个点（色散点）
s_data_trimmed_00 = s_data_00(indicesToKeep); % 修剪后的参考 Stokes 数据

% 比值 R 计算函数
a = 100; b = 5550; % 截取光纤数据点范围 (a到b)，避免前端噪声和尾端衰减


compute_ratio = @(as_data, s_data, as_ref, s_ref, a, b) ...
    (as_data(a:b) ./ s_data(a:b)) ./ (as_ref(a:b) ./ s_ref(a:b)); % 计算归一化比值 $R = \frac{AS_{temp}/S_{temp}}{AS_{ref}/S_{ref}}$

% 存储所有温度组结果的容器 (结构体数组)
all_results = struct('temp', {}, 'best_params', {}, 'scores', {}, 'num_files', {}); % 初始化结果结构体数组

% RBF 自适应参数的界限和范围设置 (用于归一化映射)
% Window/Spatial: 决定空间平滑范围，与局部噪声/方差相关
window_min = 3; window_max = 23;   % 窗口大小范围（奇数，确保中心对称）
spatial_min = 3; spatial_max = 21; % 空间标准差 σ_s 范围
v1 = 1e-8; v2 = 5e-5; % 局部方差映射到 [0, 1] 的阈值（用于自适应调整）

% Intensity/Range: 决定像素值相似度权重，与信号强度变化相关
sigma_r_min = 0.01; sigma_r_max = 0.3; % 强度标准差 σ_r 范围
s1 = 1e-6; s2 = 5e-3; % 强度标准差映射到 [0, 1] 的阈值

% Gradient: 决定梯度相似度权重，与边缘保护相关
sigma_g_min = 0.01; sigma_g_max = 0.3; % 梯度标准差 σ_g 范围
g1 = 1e-6; g2 = 5e-3; % 梯度标准差映射到 [0, 1] 的阈值

% 评分权重
alpha_score = 0.4; 
beta_score = 0.6; % S (平滑度) 权重 0.7, E (边缘保护) 权重 0.3（可调整以平衡降噪和细节保留）

% =======================================================================
% 主循环：遍历每个温度文件夹
% =======================================================================
for t_idx = 1:length(TEMP_GROUPS)
    current_temp = TEMP_GROUPS(t_idx); % 当前处理温度
    temp_folder_name = num2str(current_temp); % 文件夹名称（温度值字符串）
    path_temp = fullfile(base_path, temp_folder_name); % 当前温度文件夹完整路径
    
    fprintf('\n>>>>>>>>>> 温度 %g°C - 正在处理温度组: %g°C <<<<<<<<<<\n', current_temp, current_temp); % 输出当前温度处理信息    
    % --- 1. 动态读取文件 (核心修改: 自适应读取数量) ---
    temp_ratio_list = {}; % 初始化存储归一化比值 R 的细胞数组
    max_files_to_read = 20; % 设置读取上限（防止过多文件）
    
    % 尝试读取文件索引从 0 到 max_files_to_read - 1
    for i = 0 : max_files_to_read - 1
        file_s_name = ['s_data_', num2str(i), '.txt']; % Stokes 数据文件名
        file_as_name = ['as_data_', num2str(i), '.txt']; % Anti-Stokes 数据文件名
        full_s_path = fullfile(path_temp, file_s_name); % 完整 Stokes 文件路径
        full_as_path = fullfile(path_temp, file_as_name); % 完整 Anti-Stokes 文件路径
        
        % 检查文件是否存在
        if exist(full_s_path, 'file') && exist(full_as_path, 'file')
            % 读取并预处理 (去直流, 去色散)
            d_s = remove_dc(load(full_s_path), dc_range); % 加载并去直流 Stokes 数据
            d_as = remove_dc(load(full_as_path), dc_range); % 加载并去直流 Anti-Stokes 数据
            s_trim = d_s(indicesToKeep); % 修剪 Stokes 数据（去除色散点）
            
            % 计算归一化比值 R，并添加到列表中
            temp_ratio_list{end+1} = compute_ratio(as_data_00, s_data_trimmed_00, d_as, s_trim, a, b); % 计算并存储 R
        else
            % 如果找不到文件，则认为该温度组的文件已读取完毕，退出循环
            if i == 0
                warning('温度 %g°C 文件夹下未找到 s_data_0.txt 或路径不正确', current_temp); % 警告：无起始文件
            end
            break; 
        end
    end
    
    real_num_files = length(temp_ratio_list); % 实际读取的文件数
    if real_num_files == 0
        continue; % 跳过无数据的组
    end
    fprintf('   -> 成功读取文件数: %d 组\n', real_num_files); % 输出读取文件数
    
    % 构建 2D 数据矩阵 (行: 文件/时间，列: 距离点数)
    num_points = length(temp_ratio_list{1}); % 每个 R 曲线的点数
    combinedMatrix = zeros(real_num_files, num_points); % 初始化 2D 矩阵
    for k = 1:real_num_files
        combinedMatrix(k, :) = temp_ratio_list{k}'; % 矩阵的每一行是一个时间序列的 R 曲线（转置以匹配维度）
    end
    
    % --- 2. 自适应参数计算 (为每条 R 曲线独立计算滤波参数) ---
    
    best_params = zeros(real_num_files, 4); % 初始化存储自适应参数的矩阵 [win_size, σ_s, σ_r, σ_g]
    for k = 1:real_num_files
        signal = combinedMatrix(k, :); % 当前信号曲线
        
        % 局部方差 -> Window & Sigma_s (空间平滑参数)
        local_var = movvar(signal, 10, 'omitnan'); % 计算滑动方差（窗口大小10）
        mean_var = max(mean(local_var, 'omitnan'), eps); % 平均方差（避免零值）
        % 归一化因子 t_v: 方差越大，t_v 越大，Window/Sigma_s 越大 (平滑力度增强)
        t_v = max(0, min(1, (mean_var - v1)/(v2 - v1))); % 归一化到 [0,1]
                 t_v = round( t_v,1);

        win_size = round(window_min + t_v * (window_max - window_min)); % 计算窗口大小
        if mod(win_size, 2) == 0, win_size = win_size + 1; end % 确保窗口大小是奇数（中心对称）
        sp_sig = spatial_min + t_v * (spatial_max - spatial_min); % 计算空间标准差 σ_s
        
        % 强度标准差 -> Sigma_r (强度相似度参数 - 边缘保护)
        std_int = std(abs(diff(signal)), 'omitnan'); % 差分后的标准差，代表信号波动性
        t_int = max(0, min(1, (std_int - s1)/(s2 - s1))); % 归一化到 [0,1]
            t_int = round( t_int,2);
        sig_r = sigma_r_min + t_int * (sigma_r_max - sigma_r_min); % 计算强度标准差 σ_r
        
        % 梯度标准差 -> Sigma_g (梯度相似度参数 - 边缘保护) (1D简化估计)
        std_grad = std(abs(diff(signal)), 'omitnan'); % 梯度标准差（使用差分近似）
        t_g = max(0, min(1, (std_grad - g1)/(g2 - g1))); % 归一化到 [0,1]           
        t_g = round( t_g,2);
        sig_g = sigma_g_min + t_g * (sigma_g_max - sigma_g_min); % 计算梯度标准差 σ_g
        
        best_params(k, :) = [win_size, sp_sig, sig_r, sig_g]; % 存储该组数据的自适应参数
    end
    
    % --- 3. 执行 2D 滤波 ---
    disp('   -> 正在执行 2D 自适应 RBF 滤波...'); % 输出滤波开始信息
    % 2D 滤波利用了时间/文件间的冗余信息，进一步增强降噪效果
    filtered_matrix_2D = unified_sigma_bilateral_filter_grad( ...
        combinedMatrix, window_min, window_max, spatial_min, spatial_max, ...
        sigma_r_min, sigma_r_max, sigma_g_min, sigma_g_max, ...
        v1, v2, s1, s2, g1, g2); % 调用 2D RBF 滤波函数
    
    % --- 4. 温度解调 & 得分计算 ---
    scores = zeros(real_num_files, 3); % [Score, S, E] 存储综合得分、平滑度、边缘保护
 
% ------------------------------------------------------------------
% 步骤 5: 绘图展示 (修改：使用 Subplot 合并 R 曲线和 T 曲线)
% ------------------------------------------------------------------
if real_num_files > 0 
    % 随机选择一个信号索引用于展示（便于快速查看代表性结果）
    plot_k_idx = 2; 
    
    % 提取个体信号数据
    ratio_raw = combinedMatrix(plot_k_idx, :); % 原始 R 曲线
    ratio_filtered = filtered_matrix_2D(plot_k_idx, :); % 滤波后 R 曲线

    % 假设 ratio_raw 是您的原始比值信号向量，用于确定信号长度 N
    N = length(ratio_raw); 

    % 1. 创建距离向量
    % 横轴点数从 1 到 N
    points = 1:N; 
    % 将点数乘以转换因子 0.4 得到距离（假设单位是 'm' 或 'mm'）
    % 请根据实际情况调整 '距离' 的单位。
    distance = points * 0.4;
    
% % 创建一个新的图形窗口，包含两个子图 (2行1列)
%     figure('Name', ['温度 ', temp_folder_name, '°C - 滤波与解调效果对比 (信号 ', num2str(plot_k_idx), ')'], ...
%              'Position', [100, 100, 800, 700]); % 调整窗口大小以容纳子图
%     
    % --- 子图 1: 滤波效果对比 (R 曲线) ---
    subplot(2, 1, 1); % 激活第一个子图
    
    plot(distance, ratio_raw, 'r', 'LineWidth', 0.5, 'DisplayName', '原始比值信号 (R_{raw})'); % ***使用 distance 轴***
    hold on;
    plot(distance, ratio_filtered, 'b', 'LineWidth', 1.5, 'DisplayName', 'GWOBF滤波比值信号 (R_{RBF})'); % ***使用 distance 轴***
    
    legend('show', 'Location', 'best'); % 显示图例
    title(['温度 ', temp_folder_name, '°C - 滤波效果对比：归一化比值曲线 (R)']);
    xlabel('距离 (m)'); % ***更新 x 轴标签为距离***
    ylabel('归一化比值 (R)'); % y轴标签
    grid on; % 显示网格
    hold off;



end % end if real_num_files > 0

    % --- 6. 保存当前温度组结果 ---
    all_results(t_idx).temp = current_temp; % 保存温度
    all_results(t_idx).best_params = best_params; % 保存参数
    all_results(t_idx).scores = scores; % 保存得分
    all_results(t_idx).num_files = real_num_files; % 保存文件数
    
    disp('   -> 处理完成。'); % 输出处理完成信息
end

% =======================================================================
% 最终结果输出 (表格格式打印)
% =======================================================================
disp(' ');
disp('======================================================================================================');
disp('                                  DTS 多温度数据处理最终报告');
disp('======================================================================================================');

for t_idx = 1:length(all_results)
    res = all_results(t_idx); % 当前温度组结果
    if isempty(res.temp), continue; end % 跳过空组
    
    fprintf('\n【 温度组: %g°C | 文件数: %d 】\n', res.temp, res.num_files); % 输出温度组标题
    fprintf('------------------------------------------------------------------------------------------------------\n');
    fprintf('序号 | Window Size | Spatial (σs) | Intensity (σr) | Gradient (σg) | Score  | Smooth(S) | Edge(E)\n');
    fprintf('------------------------------------------------------------------------------------------------------\n');
    
    % 计算平均值用于汇总展示
    mean_params = mean(res.best_params, 1); % 参数平均
    mean_scores = mean(res.scores, 1); % 得分平均
    
    for k = 1:res.num_files
        fprintf('%02d   | %5d       | %8.3f     | %8.3f       | %8.3f      | %.4f | %.4f    | %.4f\n', ...
       k,res.best_params(k,1), res.best_params(k,2), res.best_params(k,3), res.best_params(k,4),res.scores(k,1), res.scores(k,2), res.scores(k,3)); % 输出每组数据
    end
    fprintf('------------------------------------------------------------------------------------------------------\n');
    fprintf('平均 | %5.1f       | %8.3f     | %8.3f       | %8.3f      | %.4f | %.4f    | %.4f\n', ...
     mean_params(1), mean_params(2), mean_params(3), mean_params(4),mean_scores(1), mean_scores(2), mean_scores(3)); % 输出平均值
    fprintf('------------------------------------------------------------------------------------------------------\n');
end

% ============================================================================================================================================
% ============================================================================================================================================
% ============================================================================================================================================
% ============================================================================================================================================
% ============================================================================================================================================
% ============================================================================================================================================
% ============================================================================================================================================
% ============================================================================================================================================
% 辅助函数
% ======================================================================

function [score, S, E] = calculate_filter_score(original_signal, filtered_signal, alpha, beta)
    % 滤波评分函数：综合平滑度和边缘保护能力
    
    % 1. 平滑度 S: 基于标准差降低比例 (降噪能力)
    std_raw = std(original_signal, 'omitnan'); % 原始信号标准差
    std_filtered = std(filtered_signal, 'omitnan'); % 滤波信号标准差
    S = (std_raw - std_filtered) / std_raw; % 降低的比例
    S = max(0, min(1, S)); % 限制 S 在 [0, 1] 范围内（避免负值或超1）
    
    % 2. 边缘保护 E: 基于梯度 MSE 的倒数/衰减 (保留信号细节能力)
    grad_raw = abs(diff(original_signal)); % 原始梯度（差分）
    grad_filtered = abs(diff(filtered_signal)); % 滤波梯度
    mse_grad = mean((grad_raw - grad_filtered).^2, 'omitnan'); % 梯度均方误差 (MSE)
    E = exp(-1000 * mse_grad); % 使用指数衰减函数，MSE 越小，E 越接近 1（可调整系数1000以控制敏感度）
    
    % 3. 综合得分
    score = alpha * S + beta * E; % S 和 E 的加权平均
end

function output_matrix = unified_sigma_bilateral_filter_grad(input_matrix, window_min, window_max, spatial_min, spatial_max, ...
        sigma_r_min, sigma_r_max, sigma_g_min, sigma_g_max, v1, v2, s1, s2, g1, g2)
    % 2D 自适应 RBF (径向基函数) 滤波，结合了空间、强度和梯度相似度
    [M, N] = size(input_matrix); % M: 文件/时间维度 (行), N: 距离/空间维度 (列)
    output_matrix = zeros(M, N); % 初始化输出矩阵   
    grad_mag = compute_gradient(input_matrix, 'sobel_4dir'); % 预先计算 2D 梯度幅值（调用梯度函数）
    max_half = floor(window_max/2); % 最大窗口半径（用于边界处理）
    std_min_th = 1e-6; std_max_th = 5e-3; % 局部标准差映射阈值（用于自适应）

    % 遍历 2D 矩阵的每个点 (i, j)
    for i = 1:M
        for j = 1:N
            % 确定局部窗口范围（处理边界，避免越界）
            r_start = max(1, i - max_half); r_end = min(M, i + max_half);
            c_start = max(1, j - max_half); c_end = min(N, j + max_half);
            
            window_data = input_matrix(r_start:r_end, c_start:c_end); % 局部数据块
            window_grad = grad_mag(r_start:r_end, c_start:c_end); % 局部梯度块
            
            % --- 局部自适应参数计算 ---
            
            % 1. 空间 σ_s (与局部标准差相关)
            local_std = std(window_data(:), 'omitnan'); % 局部标准差
            t_s = max(0, min(1, (local_std - std_min_th) / (std_max_th - std_min_th))); % 归一化
            t_s = round( t_s,1);
            sigma_s_local = spatial_min + t_s * (spatial_max - spatial_min); % 自适应 σ_s
            
            % 2. 梯度 σ_g (与局部梯度变化相关)
            std_grad_val = std(window_grad(:), 'omitnan'); % 梯度标准差
            t_g = max(0, min(1, (std_grad_val - g1) / (g2 - g1))); % 归一化
               t_g = round( t_g,2);
            sigma_g_local = sigma_g_min + t_g * (sigma_g_max - sigma_g_min); % 自适应 σ_g
            
            % 3. 强度 σ_r (与局部强度变化相关)
            std_int = std(abs(diff(window_data(:))), 'omitnan'); % 强度差分标准差
            t_int = max(0, min(1, (std_int - s1) / (s2 - s1))); % 归一化
                t_int = round( t_int,2);
            sigma_r_local = sigma_r_min + t_int * (sigma_r_max - sigma_r_min); % 自适应 σ_r
            
            % --- 计算权重 ---
            % 空间权重 (Distance G-Kernel)
            [YY, XX] = meshgrid((r_start-i):(r_end-i), (c_start-j):(c_end-j)); % 网格坐标（相对中心）
            spatial_weights = exp( -(XX'.^2 + YY'.^2) / (2 * sigma_s_local^2) ); % 高斯空间权重
            
            % 强度权重 (Range G-Kernel)
            intensity_weights = exp( -((window_data - input_matrix(i, j)).^2) / (2 * sigma_r_local^2) ); % 高斯强度权重
            
            % 梯度权重 (Gradient G-Kernel)
            center_grad = grad_mag(i,j);
            
            grad_weights = exp( ...
                -((window_grad-center_grad).^2) ...
                /(2*sigma_g_local^2));            
            % 总权重 = 空间 * 强度 * 梯度 (三边滤波/RBF核)
            total_weights = spatial_weights .* intensity_weights .* grad_weights; % 乘积权重
            weight_sum = sum(total_weights(:)); % 权重总和（用于归一化）
            
            % --- 加权平均 ---
            if weight_sum < eps
                output_matrix(i, j) = input_matrix(i, j); % 权重为零，保持原值（避免除零）
            else
                % 计算加权平均值
                output_matrix(i, j) = sum((total_weights .* window_data), 'all') / weight_sum; % 滤波值
            end
        end
    end
end

function gradient_magnitude = compute_gradient(input, method)
    % 2D 梯度幅值计算
    switch lower(method)
        case 'sobel_4dir' % 使用自定义的 5x5 Sobel 核（增强边缘检测）
            % Sobel 核用于计算 x 和 y 方向的梯度 (可替换为 MATLAB 内置函数如 imgradient)
             sobel_x = [  -1,     0,     0,     0,    1;
                        -sqrt(2), -1,     0,    1,   sqrt(2);
                         -2,   -sqrt(2),  0,   sqrt(2),  2;
                        -sqrt(2), -1,     0,    1,   sqrt(2);
                        -1,     0,     0,     0,    1 ];
                    
                    sobel_y = [  -1,     -sqrt(2),     -2,     -sqrt(2),    -1;
                        0, -1,     -sqrt(2),    -1,   0;
                         0,   0,  0,   0,  0;
                        0, 1,     sqrt(2),    1,   0;
                        1,     sqrt(2),     2,     sqrt(2),    1 ];
            
            gradient_x = conv2(input, sobel_x, 'same'); % 沿 x (距离) 方向卷积（same保持尺寸）
            gradient_y = conv2(input, sobel_y, 'same'); % 沿 y (时间/文件) 方向卷积
            gradient_magnitude = sqrt(gradient_x.^2 + gradient_y.^2); % 计算梯度幅值（欧几里得范数）
        otherwise
            error('未知梯度方法'); % 抛出错误：不支持的方法
    end
end


