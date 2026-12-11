{% macro row(mask, label) %}
{% if mask != cr.one %}
    SET LR8 LR12 ; SET LR5 LR2 ; SET LR6 CR0 ;;
    DEC LR8 1 ;;
    LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ;;
{{ label }}:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ; ADD LR5 LR5 {{ cr.pitch }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.coeff }} ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_coeff }}.L ; ACC.ADD ; INC LR6 1 ; BLT.S LR6 {{ cr.k_last }} {{ label }} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR2 1 ;;
{% endmacro %}
{% set per = (8 * in0_d3 + 511) // 512 * 4 %}
{% set groups = (in0_d2 + 7) // 8 %}
{% set live = ((in0_d2 - 1) % 8 + 1) * in0_d3 %}
    SET LR3 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
    DEC LR3 1 ; SET LR0 CR0 ;;
channel:
    SET LR2 CR0 ; SET LR7 CR0 ;;
{% if groups > 1 %}
group:
{% for i in range(per) %}
    {{ row(cr.full if i * 128 + 128 <= 8 * in0_d3 else (cr.height if i * 128 < 8 * in0_d3 else cr.one), 'g' ~ i) }}
{% endfor %}
    INC LR7 1 ; BLT.S LR7 {{ cr.group }} group ;;
{% endif %}
{% for i in range(per) %}
    {{ row(cr.full if i * 128 + 128 <= live else (cr.tail if i * 128 < live else cr.one), 't' ~ i) }}
{% endfor %}
    INC LR11 1 ; ADD LR12 LR12 {{ cr.k }} ;;
    ADD LR12 LR12 {{ cr.k }} ;;
    INC LR12 2 ; BLT.S LR11 {{ cr.n }} channel ;;
    HALT ;;
