    SET LR0 CR0 ; LD.LUT 0 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{cr.lut_rsqrt}} LR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE rsqrt CR15.L {{cr.qf_out0}}.L {{cr.seed}} LR0 ;;
    LD.MULT R1 LR0 {{cr.seed}} ; SET LR2 CR0 ;;
    INC LR2 128 ;;
    DEC LR4 1 ;;
{% if in0_d2 % 128 == 0 or in0_d2 <= 128 %}
{% if in0_d0 * in0_d1 * in0_d3 * ((in0_d2 + 127) // 128) > 1 %}
loop:
    MULT.EE LR2 {{cr.eps_scale}} 0 LR0 CR15.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR1 {{cr.last}} loop ;;
{% endif %}
    MULT.EE LR2 {{cr.eps_scale}} 0 LR0 CR15.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
{% else %}
    SET LR6 CR0 ;;
group:
    SET LR5 CR0 ;;
chunk:
    MULT.EE LR2 {{cr.eps_scale}} 0 LR0 CR15.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{act_out0}} CR15.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ; INC LR5 1 ; BLT.S LR5 {{cr.chunks_last}} chunk ;;
    MULT.EE LR2 {{cr.eps_scale}} 0 LR0 CR15.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.tail}}.L {{cr.qf_in0}}.L ; ACC.ADD ; SET LR4 LR1 ; ACTIVATE.QUANTIZE {{act_out0}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; INC LR1 1 ; INC LR6 1 ;;
    BLT.S LR6 {{cr.groups_last}} next_group ;;
    B end ;;
next_group:
    LD.MULT R0 LR1 {{cr.in0}} ; B group ;;
end:
{% endif %}
    HALT ;;
