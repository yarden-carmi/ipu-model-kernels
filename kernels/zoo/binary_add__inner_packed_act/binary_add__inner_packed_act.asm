    SET LR0 CR0 ; LD.LUT 0 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{cr.lut_rsqrt}} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{cr.lut_rsqrt}} LR0 ;;
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR4 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR0 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE rsqrt CR15.L {{cr.qf_out0}}.L {{cr.seed}} LR0 ;;
    LD.MULT R1 LR0 {{cr.seed}} ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR2 128 ; LD.MULT R0 LR1 {{cr.in0}} ; DEC LR3 1 ; SET LR5 CR0 ;;
    SET LR6 CR0 ;;
{% macro row(mask) %}
    MULT.EE LR2 {{cr.eps_scale}} 0 LR0 CR15.L {{cr.qf_out0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ; INC LR3 1 ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{cr.qf_in0}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0}} {{mask}} {{cr.qf_out0}}.L {{cr.out0}} LR3 ; LD.MULT R0 LR1 {{cr.in0}} ; INC LR5 1 ;;
{% endmacro %}
{% if in0_d2 <= 8 and in0_d2 * in0_d3 < 128 and 8 * in0_d3 <= 512 %}
short_loop:
    {{ row(cr.last_tail ~ '.L') }}
    {{ row(cr.tail ~ '.L') }}
    {{ row(cr.tail ~ '.L') }}
    {{ row(cr.tail ~ '.L') }}
    BLT.S LR4 {{cr.rows}} short_loop ;;
{% else %}
row_loop:
{% if in0_d2 > 8 %}
    SET LR10 {{lr.full_count}} ;;
    BLT.S LR6 {{lr.groups_minus_one}} mask_group ;;
{% endif %}
    SET LR10 {{lr.last_count}} ;;
mask_group:
    BLT.S LR5 LR10 mask_full ;;
    BLT.S LR10 LR5 mask_zero ;;
{% if in0_d2 > 8 %}
    BLT.S LR6 {{lr.groups_minus_one}} mask_full_tail ;;
{% endif %}
    {{ row(cr.last_tail ~ '.L') }}
    BEQ CR0 CR0 next_group ;;
{% if in0_d2 > 8 %}
mask_full_tail:
    {{ row(cr.full_tail ~ '.L') }}
    BEQ CR0 CR0 next_group ;;
{% endif %}
mask_full:
    {{ row('CR15.L') }}
    BEQ CR0 CR0 next_group ;;
mask_zero:
    {{ row(cr.tail ~ '.L') }}
next_group:
    BLT.S LR5 {{cr.group_rows}} next_row ;;
    SET LR5 CR0 ; INC LR6 1 ;;
    BLT.S LR6 {{lr.groups}} next_row ;;
    SET LR6 CR0 ;;
next_row:
    BLT.S LR4 {{cr.rows}} row_loop ;;
{% endif %}
    HALT ;;
