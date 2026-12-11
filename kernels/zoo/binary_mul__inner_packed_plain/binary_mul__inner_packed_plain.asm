{% set group_rows = (in0_d3 * 4 + 127) // 128 %}
{% set groups = in0_d2 // 4 %}
{% set rem = in0_d2 % 4 %}
{% macro row(ds, next) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR1 R0 1 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR2 CR1 2 LR0 {{ cr.active }}.L {{ cr.qf_c1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; INC LR11 1 {% if next %}; LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 1{% endif %} ;;
{% endmacro %}
{% macro group(valid, tail) %}
    LD.MULT R0 LR10 {{ cr.in0 }} ; INC LR10 1 ;;
{% for i in range(group_rows) %}
    {{ row(cr.zero ~ '.L' if i * 128 >= valid else (tail if (i + 1) * 128 > valid else cr.active ~ '.L'), not loop.last) }}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; SET LR6 CR0 ;;
    INC LR2 128 ; SET LR10 CR0 ; SET LR11 CR0 ;;
    DEC LR10 1 ; DEC LR11 1 ; SET LR13 CR0 ;;
{% if groups > 1 %}    INC LR13 {{ groups - 1 }} ;;{% endif %}
channel:
    LD.MULT.CYCLIC LR6 {{ cr.c0 }} LR0 ; SET LR12 CR0 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c2 }} LR1 ;;
    LD.MULT.CYCLIC LR6 {{ cr.c1 }} LR2 ;;
    LD.MASK LR6 {{ cr.c3 }} ;;
{% if groups > 0 %}
{% if groups <= 32 and groups * group_rows * 3 <= 450 %}
{% for g in range(groups) %}
    {{ group(in0_d3 * 4, cr.tails ~ '.L') }}
{% endfor %}
{% else %}
group_loop:
    {{ group(in0_d3 * 4, cr.tails ~ '.L') }}
    INC LR12 1 ; BLT.S LR12 LR13 group_loop ;;
{% endif %}
{% endif %}
{% if rem > 0 %}    {{ group(in0_d3 * rem, cr.tails ~ '.H') }}{% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.channel_limit }} channel ;;
    HALT ;;
