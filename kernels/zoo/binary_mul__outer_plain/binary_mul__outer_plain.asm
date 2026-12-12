{% macro row(n, tag, ds) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
    INC LR9 {{ [0, n - 2] | max }} ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR12 ; ADD LR1 LR1 {{cr.rows}} ;;
    MULT.RC.VV LR12 R0 0 LR12 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD14 LRD6 7 ;;
{% if n > 1 %}
loop_{{tag}}:
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR12 ; ADD LR1 LR1 {{cr.rows}} ;;
    MULT.RC.VV LR12 R0 0 LR12 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD14 LRD6 7 ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 LR9 loop_{{tag}} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR2 1 ;;
    SET LR5 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    SET LR15 CR0 ;;
channel:
    SUB LR1 LR4 {{cr.rows}} ; LD.MULT R0 LR4 {{cr.in1}} ;;
{% for g in range((in0_d2 + 8) // 9) %}
{% set count = [9, in0_d2 - g * 9] | min * in0_d3 %}
{% for r in range((9 * in0_d3 + 127) // 128) %}
{% set n = [128, [0, count - 128 * r] | max] | min %}
{% if n %}{{ row(n, g ~ '_' ~ r, cr.full if n == 128 else (cr.end_tail if g == (in0_d2 + 8) // 9 - 1 else cr.group_tail)) }}{% else %}
    MULT.RC.VE LR12 CR0 0 LR12 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endfor %}
{% endfor %}
    BEQ LR3 {{cr.channels}} end ; INC LR3 1 ; INC LR5 1 ;;
    ADDBI LRD14 1 ;;
    BLT.S LR5 {{cr.last_lane}} channel ;;
    SET LR5 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR4 1 ; B channel ;;
end:
    HALT ;;
