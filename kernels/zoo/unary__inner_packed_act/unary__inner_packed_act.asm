{% macro row(ds, zero=false, last=false) %}
    MULT.RC.VE LR0 {{ 'CR0' if zero else 'CR1' }} 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 {% if last %}; INC LR3 1 ; BLT.S LR3 {{ cr.all_groups_end }} group{% endif %} ;;
{% endmacro %}
{% macro rows(valid, label, tail) %}
{% set full = valid // 128 %}
{% if full > 32 %}
    SET LR4 CR0 ;;
{{ label }}_full:
    {{ row(cr.out_full) }}
    INC LR4 1 ; BLT.S LR4 {{ full - 1 }} {{ label }}_full ;;
{% else %}
{% for i in range(full) %}{{ row(cr.out_full, last=loop.last and valid % 128 == 0 and out0_d2 % 4 == 0) }}{% endfor %}
{% endif %}
{% if valid % 128 %}{{ row(tail, last=out0_d2 % 4 == 0) }}{% endif %}
{% set zeros = (4 * out0_d3 + 127) // 128 - (valid + 127) // 128 %}
{% if zeros > 32 %}
    SET LR4 CR0 ;;
{{ label }}_zero:
    {{ row(cr.zero, true) }}
    INC LR4 1 ; BLT.S LR4 {{ zeros - 1 }} {{ label }}_zero ;;
{% else %}
{% for i in range(zeros) %}{{ row(cr.zero, true) }}{% endfor %}
{% endif %}
{% endmacro %}
    DEC LR1 1 ; DEC LR2 1 ; SET LR5 {{ cr.groups_per_channel }} ;;
    LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR1 1 ;;
group:
{% if out0_d2 % 4 %}
    BNE LR5 CR0 normal ;;
    {{ rows((out0_d2 % 4) * out0_d3, 'partial', cr.odd_tail) }}
    SET LR5 {{ cr.groups_per_channel }} ; B finish ;;
normal:
{% endif %}
    {{ rows(4 * out0_d3, 'normal', cr.out_tail) }}
{% if out0_d2 % 4 %}
    DEC LR5 1 ;;
finish:
{% endif %}
{% if out0_d2 % 4 or (4 * out0_d3 // 128 > 32 and 4 * out0_d3 % 128 == 0) %}
    INC LR3 1 ; BLT.S LR3 {{ cr.all_groups_end }} group ;;
{% endif %}
    HALT ;;
