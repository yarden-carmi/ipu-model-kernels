{% if in0_d0 == 1 and in0_d1 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; DEC LR2 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ;;
single_rows:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR2 1 ; ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.in0 }} LR0 ; INC LR3 1 ; BLT.S LR3 {{ lr.single_last }} single_rows ;;
    HALT ;;
{% else %}
{# Gather the two batches into alternating output lanes. #}
{% macro group(start, count, tag, load_second=false) %}
    SET LR4 CR0 ; SET LR5 CR0 {% if load_second %}; LD.MULT R1 LR3 {{ cr.in0 }}{% endif %} ;;
    DEC LR4 2 ; {% if start %}INC LR5 {{ start - 1 }}{% else %}DEC LR5 1{% endif %} ;;
g0_{{ tag }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 2 ; INC LR5 1 ; BLT.S LR5 {{ cr.end0 if start == 0 and count == 64 else cr.end1 if start == 64 and count == 64 else cr.endtail }} g0_{{ tag }} ;;
    SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR4 1 ; INC LR5 127 ;;
{% if start %}
    INC LR5 {{ start }} ;;
{% endif %}
g1_{{ tag }}:
    MULT.EE LR5 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 2 ; INC LR5 1 ; BLT.S LR5 {{ lr.end0b if start == 0 and count == 64 else lr.end1b if start == 64 and count == 64 else lr.endtailb }} g1_{{ tag }} ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail if count < 64 else cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR6 CR0 ;;
xloop:
    SET LR7 CR0 ;;
{% if in0_d1 // 128 > 0 %}
chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR3 LR1 {{ cr.plane }} ;;
    {{ group(0, 64, 'a', true) }}
    {{ group(64, 64, 'b') }}
    INC LR1 1 ; INC LR7 1 ; BLT.S LR7 {{ cr.chunklast }} chunk ;;
{% endif %}
{% if in0_d1 % 128 %}
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR3 LR1 {{ cr.plane }} ;;
    {{ group(0, [in0_d1 % 128, 64] | min, 'c', true) }}
{% if in0_d1 % 128 > 64 %}
    {{ group(64, in0_d1 % 64, 'd') }}
{% endif %}
    INC LR1 1 ;;
{% endif %}
    INC LR6 1 ; BLT.S LR6 {{ cr.xlast }} xloop ;;
    HALT ;;
{% endif %}
