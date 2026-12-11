{% macro row(ds, last=false, inner=false) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 {% if last %}; INC LR3 1 ; BLT.S LR3 {{ cr.all_groups_end }} group{% elif inner %}; INC LR4 1 ; BLT.S LR4 {{ cr.blocks_end }} blocks{% endif %} ;;
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
group:
{% if (out0_d3 + 127) // 128 > 32 %}
    SET LR4 CR0 ;;
blocks:
    {{ row(cr.out_full, inner=true) }}
    {{ row(cr.out_tail, last=true) }}
{% else %}
{% for b in range((out0_d3 + 127) // 128) %}
    {{ row(cr.out_tail if loop.last else cr.out_full, last=loop.last) }}
{% endfor %}
{% endif %}
    HALT ;;
