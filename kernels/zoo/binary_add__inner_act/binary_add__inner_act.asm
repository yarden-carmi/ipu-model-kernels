    SET LR0 CR0 ; SET LR11 CR0 ; LD.LUT 0 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; INC LR11 128 ; LD.LUT 1 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{cr.lut_rsqrt}} LR0 ;;
    SET LR0 CR0 ; LD.MULT R0 LR0 {{cr.in0}} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE rsqrt CR15.L {{cr.qf_out0}}.L {{cr.seed}} LR0 ;;
    LD.MULT R1 LR0 {{cr.seed}} ; SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
batch_loop:
    SET LR4 CR0 ; SET LR5 LR2 ;;
row_loop:
    SET LR6 CR0 ; SET LR7 LR5 ;;
lane_loop:
    SET LR8 CR0 ; SET LR9 LR7 ; SET LR10 CR0 ; LD.MULT R0 LR9 {{cr.in0}} ;;
    DEC LR10 1 ;;
{% if in0_d1 <= 32 %}
{% macro gather() %}
    MULT.EE LR6 CR1 0 LR0 CR15.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR10 {{cr.one}}.L ; ADD LR9 LR9 {{cr.plane}} ; INC LR10 1 ; LD.MULT R0 LR9 {{cr.in0}} ;;
{% endmacro %}
{% for i in range(in0_d1) %}{{ gather() }}{% endfor %}
{% else %}
channel_loop:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR10 {{cr.one}}.L ; ADD LR9 LR9 {{cr.plane}} ; INC LR8 1 ; INC LR10 1 ; LD.MULT R0 LR9 {{cr.in0}} ; BLT.S LR8 {{cr.channels}} channel_loop ;;
{% endif %}
    MULT.EE LR11 {{cr.eps_scale}} 0 LR0 CR15.L {{cr.qf_out0}}.L ; ACC.ADD ;;
    SET LR12 LR3 ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR12 ; INC LR3 1 ; INC LR6 1 ; BLT.S LR6 LR15 lane_loop ;;
    ADD LR5 LR5 CR1 ; INC LR4 1 ; BLT.S LR4 {{cr.d2}} row_loop ;;
    ADD LR2 LR2 LR14 ; INC LR1 1 ; BLT.S LR1 {{cr.d0}} batch_loop ;;
    HALT ;;
