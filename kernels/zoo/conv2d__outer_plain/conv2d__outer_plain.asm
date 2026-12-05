{% set ib = (in0_d1 + 127)//128 %}
{% set pack = 128//out0_d3 %}
{% set usual = kh == 3 and kw == 3 and padding == 1 and stride == 1 and in0_d2 == out0_d2 and in0_d3 == out0_d3 %}
{% set point = kh == 1 and kw == 1 and padding == 0 and out0_d2 * stride <= in0_d2 and out0_d3 * stride <= in0_d3 %}
{% macro tap(y,x) %}
    SET LR8 LR3 ; SET LR9 LR4 ; SET LR10 LR5 ;;
{% if y %}    INC LR8 {{y}} ; INC LR10 {{y * in0_d3 * ib}} ;;{% endif %}
{% if x %}    INC LR9 {{x}} ; INC LR10 {{x * ib}} ;;{% endif %}
{% if not point and (not usual or y == 0) %}    BLT.S LR8 CR0 skip_{{y}}_{{x}} ;;{% endif %}
{% if not point and (not usual or y == 2) %}    BGE.S LR8 {{cr.hw}}.H skip_{{y}}_{{x}} ;;{% endif %}
{% if not point and (not usual or x == 0) %}    BLT.S LR9 CR0 skip_{{y}}_{{x}} ;;{% endif %}
{% if not point and (not usual or x == 2) %}    BGE.S LR9 {{cr.hw}}.L skip_{{y}}_{{x}} ;;{% endif %}
{% for c in range(ib) %}
    LD.MULT.CYCLIC LR10 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR7 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR11 {{cr.full}}.L ; INC LR7 1 ; LD.MULT R0 LR7 {{cr.weights}} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR11 {{cr.full}}.L ; INC LR7 1 ; INC LR10 1 ;;
{% endfor %}
{% if not point and (not usual or y != 1 or x != 1) %}    B end_{{y}}_{{x}} ;;
skip_{{y}}_{{x}}:
    INC LR7 {{2*ib}} ;;
end_{{y}}_{{x}}:
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR6 CR0 ;;
channel:
    SET LR3 CR0 ; SET LR5 {{cr.base}} ; SET LR11 CR0 ;;
{% if padding %}    DEC LR3 {{padding}} ;;{% endif %}
row:
    SET LR4 CR0 ;;
{% if padding %}    DEC LR4 {{padding}} ;;{% endif %}
pixel:
    SET LR7 LR6 ; LD.MULT.CYCLIC LR7 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR11 {{cr.one}}.L ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{cr.weights}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR11 {{cr.one}}.L ; INC LR7 1 ;;
{% for y in range(kh) %}{% for x in range(kw) %}{{tap(y,x)}}{% endfor %}{% endfor %}
    INC LR11 1 ; INC LR4 {{stride}} ; INC LR5 {{stride*ib}} ;;
    BLT.S LR4 {{cr.ends}}.L pixel ;;
    INC LR3 {{stride}} ; ADD LR5 LR5 {{cr.rowstep}} ;;
    BLT.S LR11 {{cr.packsize}} no_store ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; SET LR11 CR0 ;;
    INC LR2 1 ;;
no_store:
    BLT.S LR3 {{cr.ends}}.H row ;;
{% if out0_d2 % pack %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
    INC LR2 1 ;;
{% endif %}
    INC LR6 {{2 * (1 + kh * kw * ib)}} ; INC LR1 1 ;;
    BLT.S LR1 {{cr.out0_d1}} channel ;;
    HALT ;;
