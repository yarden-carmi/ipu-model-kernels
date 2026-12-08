{% macro fast(last=false, ds=cr.tail, branch='fast_row') %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ; SET LR6 LR5 ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR6 {% if last %}; HALT{% else %}; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.in0 }} {% if branch %}; BLT.S LR5 {{ cr.fast_limit }} {{ branch }}{% endif %}{% endif %} ;;
{% endmacro %}
    LD.MULT R0 LR0 {{ cr.in0 }} ;;
{% set pack = [1, 128 // out0_d1] | max %}
{% if pack > 1 and out0_d3 % pack != 0 %}
{% set groups = (out0_d3 + pack - 1) // pack %}
    SET LR7 CR0 ; SET LR8 {{ cr.plane_limit }} ;;
plane:
    SET LR9 CR0 ; SET LR10 {{ cr.group_limit }} ;;
full_row:
    {{ fast(false, cr.tail, '') }}
    INC LR9 1 ; BLT.S LR9 LR10 full_row ;;
    {{ fast(false, cr.last_tail, '') }}
    INC LR7 1 ; BLT.S LR7 LR8 plane ;;
    HALT ;;
{% else %}
{% if out0_d0 * out0_d2 * ((out0_d3 + pack - 1) // pack) * ((out0_d1 + 127) // 128) > 1 %}
fast_row:
    {{ fast() }}
{% endif %}
    {{ fast(true) }}
{% endif %}
