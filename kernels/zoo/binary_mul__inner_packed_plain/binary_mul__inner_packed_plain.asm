{% set chunks = (in0_d3 * 9 + 127) // 128 %}
{% set lastwidth = ((in0_d2 - 1) % 9 + 1) * in0_d3 %}
{% macro row(ds, next=true) %}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.ds_full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; INC LR4 1 ; INC LR1 1 {% if next %}; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 {% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
channel:
    SET LR3 CR0 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
    BEQ {{ cr.groups_last }} CR0 last_group ;;
group:
    {% for i in range(chunks) %}
    {{ row(cr.ds_tail if i == chunks - 1 else cr.ds_full) }}
    {% endfor %}
    INC LR3 1 ;;
    BLT.S LR3 {{ cr.groups_last }} group ;;
last_group:
    {% for i in range(chunks) %}
    {% if lastwidth >= (i + 1) * 128 %}
    {{ row(cr.ds_full, i != chunks - 1) }}
    {% elif lastwidth > i * 128 %}
    {{ row(cr.ds_last, i != chunks - 1) }}
    {% else %}
    {{ row(cr.ds_zero, i != chunks - 1) }}
    {% endif %}
    {% endfor %}
    INC LR2 1 ; BLT.S LR2 {{ cr.channel_last }} channel ;;
    HALT ;;
