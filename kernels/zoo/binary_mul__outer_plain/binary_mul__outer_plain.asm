{% macro row(n, tag, ds) %}
    SET LR6 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR9 CR0 ;;
    INC LR9 {{ [0, n - 2] | max }} ;;
{% if broadcast == 'none' %}
    ADD LR1 LR1 {{cr.rows}} ; LD.MULT R0 LR1 {{cr.in1}} ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR12 ;;
{% else %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR12 ; ADD LR1 LR1 {{cr.rows}} ;;
{% endif %}
    MULT.RC.VV LR12 R0 0 LR12 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD14 LRD6 7 ;;
{% if n > 1 %}
loop_{{tag}}:
{% if broadcast == 'none' %}
    ADD LR1 LR1 {{cr.rows}} ; LD.MULT R0 LR1 {{cr.in1}} ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR12 ;;
{% else %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR12 ; ADD LR1 LR1 {{cr.rows}} ;;
{% endif %}
    MULT.RC.VV LR12 R0 0 LR12 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD14 LRD6 7 ; ADDBI LRD6 1 ; INC LR8 1 ; BLT.S LR8 LR9 loop_{{tag}} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR2 1 ; SET LR5 CR0 ; SET LR12 CR0 ;;
    SET LR14 CR0 ; SET LR15 CR0 ;;
channel:
    SUB LR1 LR4 {{cr.rows}} ;;
{% if broadcast != 'none' %}
    LD.MULT R0 LR4 {{cr.in1}} ;;
{% endif %}
    SET LR10 CR0 ;;
height:
{% for r in range((in0_d3 + 127) // 128) %}
{% set n = [128, in0_d3 - 128 * r] | min %}
    {{ row(n, r, cr.full if n == 128 else cr.end_tail) }}
{% endfor %}
    INC LR10 1 ; BLT.S LR10 {{cr.height_end}} height ;;
    BEQ LR3 {{cr.channels}} end ; INC LR3 1 ; INC LR5 1 ;;
    ADDBI LRD14 1 ;;
    BLT.S LR5 {{cr.last_lane}} channel ;;
    SET LR5 CR0 ; SET LR14 CR0 ; SET LR15 CR0 ;;
    INC LR4 1 ; B channel ;;
end:
    HALT ;;
