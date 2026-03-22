`timescale 1ns / 1ns

module myfft_tb();
    
    reg Clk;
    reg Reset_n;

    wire s_axis_config_tready;
    
    reg s_axis_data_tvalid;
    wire s_axis_data_tready;
    reg s_axis_data_tlast;
    
    wire [23:0]m_axis_data_tuser;
    wire m_axis_data_tvalid;
    //reg m_axis_data_tready;
    wire m_axis_data_tlast;
    wire [7:0]m_axis_status_tdata;
    
    wire event_frame_started, event_tlast_unexpected, event_tlast_missing, event_status_channel_halt, event_data_in_channel_halt, event_data_out_channel_halt;
    
    reg [15:0]input_r;
    reg [15:0]input_i;//输入数据
    wire [31:0] out_im1_f;
    wire [31:0] out_re1_f;//输出数据
    
    reg  [15:0] in_r [0:1023]; 
    reg  [15:0] in_i [0:1023];
    
    reg [11:0]count;//计数1024
    reg data_finish_flag;
    
    reg  [31:0] fft_i_out;
    reg  [31:0] fft_q_out;
    reg  [64:0] fft_abs;
    
  // FFT模块实例化
    xfft_0 FFT_0 (
      .aclk(Clk),//时钟                                               // input wire aclk
      .aresetn(Reset_n),//复位                                          // input wire aresetn
      
      .s_axis_config_tdata(8'd1),//数据配置-fft                  // input wire [7 : 0] s_axis_config_tdata
      .s_axis_config_tvalid(1'd1),//配置使能                // input wire s_axis_config_tvalid
      .s_axis_config_tready(s_axis_config_tready),//配置就绪信号                // output wire s_axis_config_tready
      
      // 输入数据总线[31:0] = {虚部,实部}
      .s_axis_data_tdata({input_i,input_r}),//输入数据                      // input wire [31 : 0] s_axis_data_tdata
      .s_axis_data_tvalid(s_axis_data_tvalid),// 输入数据有效                    // input wire s_axis_data_tvalid
      .s_axis_data_tready(s_axis_data_tready),// FFT准备接收                    // output wire s_axis_data_tready
      .s_axis_data_tlast(s_axis_data_tlast), // 帧结束标志                     // input wire s_axis_data_tlast
      
      // 输出数据总线[31:0] = {虚部 实部}
      .m_axis_data_tdata({out_im1_f,out_re1_f}),                      
      .m_axis_data_tvalid(m_axis_data_tvalid),// 输出数据有效     
      .m_axis_data_tuser(m_axis_data_tuser),//输出频点值               // output wire m_axis_data_tvalid
      .m_axis_data_tready(1'd1),// 始终准备接收输出                // input wire m_axis_data_tready
      .m_axis_data_tlast(m_axis_data_tlast), // 输出帧结束                     // output wire m_axis_data_tlast
      
      // 状态监测信号
      .event_frame_started(event_frame_started),                  // output wire event_frame_started
      .event_tlast_unexpected(event_tlast_unexpected),            // output wire event_tlast_unexpected
      .event_tlast_missing(event_tlast_missing),                  // output wire event_tlast_missing
      .event_status_channel_halt(event_status_channel_halt),      // output wire event_status_channel_halt
      .event_data_in_channel_halt(event_data_in_channel_halt),    // output wire event_data_in_channel_halt
      .event_data_out_channel_halt(event_data_out_channel_halt)  // output wire event_data_out_channel_halt
    );
    
    //定义时钟单元
    initial Clk = 1;
    always #10 Clk = ~Clk;
     
    // 初始化输入数据（从文件读取）
    initial begin
    $readmemh("C:/Users/chen/Desktop/matlabws/fft_input_r_30kHz.txt",in_r);
    $readmemh("C:/Users/chen/Desktop/matlabws/fft_input_i_30kHZ.txt",in_i);
    end
    
    always @ (posedge Clk or negedge Reset_n) begin
        if(!Reset_n) begin
            s_axis_data_tvalid <= 1'b0;  // 输入数据无效
            input_r <= 16'd0;
            input_i <= 16'd0;
            s_axis_data_tlast  <= 1'b0;  // 非帧结束
            data_finish_flag  <= 1'b0;   // 数据发送未完成
            count <= 12'b0;              // 计数器清零
            //Reset_n <= 1'b1;               // 释放复位（复位结束）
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
    
    always @ (posedge Clk) begin
    if(m_axis_data_tvalid) begin
        fft_q_out <= out_im1_f;  // Q = 虚部
        fft_i_out <= out_re1_f;  // I = 实部
        end
    end
    
    always @ (posedge Clk) begin
        if(m_axis_data_tvalid) begin
            fft_abs <= ($signed(out_im1_f)*$signed(out_im1_f)) + 
                      ($signed(out_re1_f)*$signed(out_re1_f));
        end
    end
    
    // 定义文件句柄 - 分别用于实部和虚部
    integer fft_real_file, fft_imag_file;
    
    
    initial begin 
        Reset_n = 0;
        #2000;
        Reset_n = 1;
        // 打开两个文件分别用于存储实部和虚部
        fft_real_file = $fopen("C:/Users/chen/Desktop/matlabws/fft_output_real_30KHz.txt", "w");
        fft_imag_file = $fopen("C:/Users/chen/Desktop/matlabws/fft_output_imag_30KHz.txt", "w");
        if (!fft_real_file || !fft_imag_file) begin
            $display("Error: Could not open output files.");
            $finish;
        end
        #83_000;
        $fclose(fft_real_file);
        $fclose(fft_imag_file);
        $stop;
    end
    
    // 捕获FFT输出并分别写入实部和虚部文件
    always @ (posedge Clk) begin
        if(m_axis_data_tvalid) begin
            fft_q_out <= out_im1_f;  // Q = 虚部
            fft_i_out <= out_re1_f;  // I = 实部
            
            // 将实部写入实部文件
            $fdisplay(fft_real_file, "%h", out_re1_f);
            
            // 将虚部写入虚部文件
            $fdisplay(fft_imag_file, "%h", out_im1_f);
            
            // 可选：在控制台显示输出
            $display("FFT Output: Real = %h, Imag = %h", out_re1_f, out_im1_f);
        end
    end
endmodule