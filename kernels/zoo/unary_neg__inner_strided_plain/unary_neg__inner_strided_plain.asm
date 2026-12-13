{% set full = cr.ds_row ~ '.L' %}
{% set half = cr.ds_row ~ '.H' %}
{% macro store(ptr) -%}
ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ half }} {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ ptr }}
{%- endmacro %}
{% macro row(h, prefetch) %}
    {# Keep the selected 32 lanes from each cyclic window. The second
       stride overwrites the first stride's unused upper half. #}
    MULT.RC.VE LR8 {{ cr.neg_one }} 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.STRIDE 32 off on LR0 ; LD.MULT R0 LR4 {{ cr.in1 }} ; INC LR6 1 ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.STRIDE 32 off on_inv LR1 ; ACTIVATE.QUANTIZE identity {{ half }} {{ cr.qf_in1 }}.L {{ cr.rotated }} LR0 ;;
    LD.MULT.CYCLIC LR0 {{ cr.rotated }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in2 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in2 }}.L ; ACC.ADD ; {{ store('LR5') }} ; INC LR3 2 ;;
    {{ store('LR6') }} {% if prefetch %}; INC LR5 1 ; INC LR4 1 ; ADD LR2 LR2 {{ cr.source_step }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ; BLT.S LR4 {{ cr.penultimate }} row{{ h }}{% endif %} ;;
{% endmacro %}
{% macro head(h) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR7 CR0 ;;
    INC LR2 2 ; INC LR7 {{ 96 + 64*h }} ; SET LR8 CR0 ;;
    INC LR8 {{ 160 + 64*h }} ; SET LR4 CR0 {% if h %}; INC LR3 1{% endif %} ;;
    ADD LR5 LR6 {{ cr.plane }} ; DEC LR6 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR10 ;;
{% if out0_d2 > 1 %}
row{{ h }}:
    {{ row(h, true) }}
{% endif %}
    {{ row(h, false) }}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR1 ; SET LR10 CR0 ;;
    INC LR10 128 ; SET LR6 CR0 ;;
    {{ head(0) }}
    ADD LR6 LR6 {{ cr.plane }} ;;
    INC LR6 1 ;;
    {{ head(1) }}
    HALT ;;
