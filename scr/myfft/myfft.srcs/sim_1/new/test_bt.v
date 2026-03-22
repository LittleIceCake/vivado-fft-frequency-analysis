`timescale 1ns / 1ns

module test_tb();
    
    reg Clk;
    reg Reset_n;

    wire s_axis_config_tready;
    
    reg s_axis_data_tvalid;
    wire s_axis_data_tready;
    reg s_axis_data_tlast;
    
    wire [23:0]m_axis_data_tuser;
    wire m_axis_data_tvalid;
    wire m_axis_data_tlast;
    wire [7:0]m_axis_status_tdata;
    
    wire event_frame_started, event_tlast_unexpected, event_tlast_missing, 
        event_status_channel_halt, event_data_in_channel_halt, event_data_out_channel_halt;
    
    reg [31:0]input_r;  // 改为32位浮点数
    reg [31:0]input_i;  // 改为32位浮点数
    wire [31:0] out_im1_f;  // 改为32位浮点数
    wire [31:0] out_re1_f;  // 改为32位浮点数
    
    reg  [31:0] in_r [0:1023];  // 改为32位浮点数数组
    reg  [31:0] in_i [0:1023];  // 改为32位浮点数数组
    
    reg [11:0]count;  // 计数1024
    reg data_finish_flag;
    
    reg  [31:0] fft_i_out;  // 改为32位浮点数
    reg  [31:0] fft_q_out;  // 改为32位浮点数
    reg  [63:0] fft_abs;    // 扩大位宽以适应浮点数计算结果
    
    // FFT模块实例化
    // 注意: 需要确保Vivado中的FFT IP核配置为浮点模式
    xfft_1 FFT_0 (
      .aclk(Clk),                              // input wire aclk
      .aresetn(Reset_n),                       // input wire aresetn
      
      .s_axis_config_tdata(8'd1),              // input wire [7 : 0] s_axis_config_tdata
      .s_axis_config_tvalid(1'd1),             // input wire s_axis_config_tvalid
      .s_axis_config_tready(s_axis_config_tready), // output wire s_axis_config_tready
      
      // 输入数据总线[63:0] = {虚部[31:0], 实部[31:0]}
      .s_axis_data_tdata({input_i, input_r}),  // input wire [63 : 0] s_axis_data_tdata
      .s_axis_data_tvalid(s_axis_data_tvalid), // input wire s_axis_data_tvalid
      .s_axis_data_tready(s_axis_data_tready), // output wire s_axis_data_tready
      .s_axis_data_tlast(s_axis_data_tlast),   // input wire s_axis_data_tlast
      
      // 输出数据总线[63:0] = {虚部[31:0], 实部[31:0]}
      .m_axis_data_tdata({out_im1_f, out_re1_f}), // output wire [63 : 0] m_axis_data_tdata
      .m_axis_data_tvalid(m_axis_data_tvalid), // output wire m_axis_data_tvalid
      .m_axis_data_tuser(m_axis_data_tuser),   // output wire [23 : 0] m_axis_data_tuser
      .m_axis_data_tready(1'd1),               // input wire m_axis_data_tready
      .m_axis_data_tlast(m_axis_data_tlast),   // output wire m_axis_data_tlast
      
      // 状态监测信号
      .event_frame_started(event_frame_started),
      .event_tlast_unexpected(event_tlast_unexpected),
      .event_tlast_missing(event_tlast_missing),
      .event_status_channel_halt(event_status_channel_halt),
      .event_data_in_channel_halt(event_data_in_channel_halt),
      .event_data_out_channel_halt(event_data_out_channel_halt)
    );
    
    // 定义时钟单元
    initial Clk = 1;
    always #10 Clk = ~Clk;
    
    initial begin 
        Reset_n = 0;
        #10000;
        Reset_n = 1;
        #1000_000;
        $stop;
    end
    
    // 初始化输入数据（从文件读取32位浮点数的十六进制表示）
    initial begin
        $readmemh("C:/Users/chen/Desktop/matlabws/fft_input_r_30kHZ_float32.txt", in_r);  // 读取实部数据
        $readmemh("C:/Users/chen/Desktop/matlabws/fft_input_i_30kHZ_float32.txt", in_i);  // 读取虚部数据
    end
    
    always @ (posedge Clk or negedge Reset_n) begin
        if(!Reset_n) begin
            s_axis_data_tvalid <= 1'b0;  // 输入数据无效
            input_r <= 32'd0;
            input_i <= 32'd0;
            s_axis_data_tlast  <= 1'b0;  // 非帧结束
            data_finish_flag  <= 1'b0;   // 数据发送未完成
            count <= 12'b0;              // 计数器清零
        end
        else if (s_axis_data_tready) begin 
            if(count == 12'd1023) begin   // 发送第1024个数据（0~1023）
                s_axis_data_tvalid <= 1'b1;  // 数据有效
                s_axis_data_tlast  <= 1'b1;  // 最后一个数据，置高tlast
                input_r <= in_r[count];
                input_i <= in_i[count];
                count <= 12'd0;          // 计数器清零
                data_finish_flag <= 1'b1; // 标记数据发送完成
            end
            else begin
                s_axis_data_tvalid <= 1'b1;  // 数据有效
                s_axis_data_tlast  <= 1'b0;  // 非最后一个数据
                input_r <= in_r[count];
                input_i <= in_i[count];
                count <= count + 12'b1;  // 计数器递增
            end
        end
        else begin
            s_axis_data_tvalid <= 1'b0;  // FFT未准备好时，数据无效
            s_axis_data_tlast  <= 1'b0;  // 非帧结束
            input_r <= input_r;
            input_i <= input_i;
        end
    end
    
    // 捕获FFT输出结果
    always @ (posedge Clk) begin
        if(m_axis_data_tvalid) begin
            fft_q_out <= out_im1_f;  // Q = 虚部
            fft_i_out <= out_re1_f;  // I = 实部
        end
    end
    
    // 计算幅度平方（浮点数需要特殊处理）
    // 注意：Verilog不支持直接浮点运算，这里只是存储原始数据
    // 实际幅度计算需要在外部处理（如MATLAB或C中）
    always @ (posedge Clk) begin
        if(m_axis_data_tvalid) begin
            fft_abs <= {out_im1_f, out_re1_f};  // 简单拼接，实际计算需要浮点运算单元
        end
    end

// 添加文件句柄和结束标志
integer fout_re, fout_im;
reg simulation_finished = 0;

initial begin
    // 打开文件
    fout_re = $fopen("C:/Users/chen/Desktop/matlabws/fft_output_real.txt", "w");
    fout_im = $fopen("C:/Users/chen/Desktop/matlabws/fft_output_imag.txt", "w");
    
    // 等待仿真结束
    #1000_000;  // 与您的仿真时长匹配
    simulation_finished = 1;
    $fclose(fout_re);
    $fclose(fout_im);
    $display("Data export completed!");
    $stop;
end

// 数据导出逻辑
always @(posedge Clk) begin
    if (m_axis_data_tvalid && !simulation_finished) begin
        // 导出 IEEE 754 十六进制格式
        $fwrite(fout_re, "%h\n", out_re1_f);
        $fwrite(fout_im, "%h\n", out_im1_f);
    end
end
    
endmodule