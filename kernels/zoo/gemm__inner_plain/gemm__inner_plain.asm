{# K stays in the handed input rows; each scalar selects a vector of
   weights for one output tile. Stream the next weight in the MAC word. #}
{% macro mac(lane) %}
    MULT.RC.VE LR0 {{lane}} 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR12 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; SET LR8 {{cr.s0_m}} ;;
    DEC LR5 1 ; DEC LR12 1 ; DEC LR1 1 ;;
    INC LR9 125 ; INC LR10 {{(s0_k - 1) % 128 + 1}} ; INC LR13 127 ;;
    INC LR14 {{(s0_k - 1) % 128}} ;;
    DEC LR10 3 ;;
row:
    SET LR4 CR0 ; SET LR11 {{cr.tiles}} ;;
tile:
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; SET LR6 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ;;
{% for j in range((s0_k + 127) // 128) %}
{% set count = [128, s0_k - 128*j] | min %}
    LD.MULT R0 LR6 {{cr.in0}} ; INC LR6 1 ; SET LR3 LR12 ;;
{% if count > 1 %}
lane_{{j}}:
    {{ mac('LR3') }} ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR3 1 ; BLT.S LR3 {{'LR9' if count == 128 else 'LR10'}} lane_{{j}} ;;
{% endif %}
    {{ mac('LR13' if count == 128 else 'LR14') }} ; INC LR4 1{% if not loop.last %} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0{% else %} ; LD.MULT R0 LR5 {{cr.in1}} ; INC LR5 1 ; DEC LR11 1{% endif %} ;;
{% endfor %}
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD{% if s0_n % 128 %} ; BEQ LR11 CR0 tail{% endif %} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; BNE LR11 CR0 tile ;;
{% if s0_n % 128 %}
tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
{% endif %}
    SET LR1 LR6 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
    HALT ;;
