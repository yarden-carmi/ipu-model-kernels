{% macro row(ds, zero=false, last=false) %}
    MULT.RC.VE LR0 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 {% if last %}; INC LR3 1 ; BLT.S LR3 {{ cr.all_groups_end }} group{% endif %} ;;
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ; SET LR5 {{ cr.groups_per_channel }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
group:
{% if out0_d2 % 2 == 0 and (2 * out0_d3 + 127) // 128 <= 32 %}
{% for b in range((2 * out0_d3 + 127) // 128) %}
    {{ row(cr.out_tail if loop.last else cr.out_full, last=loop.last) }}
{% endfor %}
    HALT ;;
{% else %}
{% if out0_d2 % 2 %}
    BNE LR5 CR1 normal ;;
{% if (2 * out0_d3 + 127) // 128 <= 32 %}
{% for b in range((2 * out0_d3 + 127) // 128) %}
{% if b * 128 >= out0_d3 %}
    {{ row(cr.out_full, true) }}
{% elif (b + 1) * 128 > out0_d3 %}
    {{ row(cr.odd_tail) }}
{% else %}
    {{ row(cr.out_full) }}
{% endif %}
{% endfor %}
{% else %}
    SET LR4 {{ cr.odd_full_blocks }} ;;
odd_full:
    {{ row(cr.out_full) }}
    DEC LR4 1 ; BNE LR4 CR0 odd_full ;;
{% if out0_d3 % 128 %}
    {{ row(cr.odd_tail) }}
{% endif %}
    SET LR4 {{ cr.odd_zero_blocks }} ;;
odd_zero:
    {{ row(cr.out_full, true) }}
    DEC LR4 1 ; BNE LR4 CR0 odd_zero ;;
{% endif %}
    SET LR5 {{ cr.groups_per_channel }} ; B finish ;;
normal:
{% endif %}
{% if 2 * out0_d3 > 128 %}
    SET LR4 CR0 ;;
block:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ; INC LR4 1 ; BLT.S LR4 {{ cr.blocks_end }} block ;;
{% endif %}
    {{ row(cr.out_tail) }}
{% if out0_d2 % 2 %}
    DEC LR5 1 ;;
finish:
{% endif %}
    INC LR3 1 ; BLT.S LR3 {{ cr.all_groups_end }} group ;;
    HALT ;;
{% endif %}
