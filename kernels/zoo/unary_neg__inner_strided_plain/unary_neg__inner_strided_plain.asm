{% set full = cr.full_tail ~ '.L' %}
{% set half = cr.full_tail ~ '.H' %}
{% macro store(offset) -%}
ACTIVATE.QUANTIZE identity {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} {{ offset }}
{%- endmacro %}
{% macro head(h) %}
    {# The source head sits in a cyclic window starting at 128 + 64*h. #}
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    INC LR7 {{ 160 + 64*h }} ; INC LR8 {{ 96 + 64*h }} ; INC LR9 {{ h }} ;;
    MULT.RC.VE LR7 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.SUB.FIRST ;;
    MULT.RC.VE LR8 CR1 0 LR0 {{ full }} {{ cr.qf_in0 }}.L ; ACC.STRIDE 32 off on_inv LR1 ; ACTIVATE.QUANTIZE identity {{ half }} {{ cr.qf_in1 }}.L {{ cr.tail }} LR0 ;;

    SET LR5 CR0 ; SET LR2 CR0 ; SET LR11 CR0 ;;
    INC LR2 {{ h }} ; INC LR11 {{ h + 2 }} ; DEC LR4 1 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in3 }} LR0 ;;
cache{{h}}:
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in3 }}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT.CYCLIC LR11 {{ cr.in3 }} LR10 ; INC LR4 1 ;;
    MULT.RC.VE LR10 CR1 0 LR0 {{ full }} {{ cr.qf_in3 }}.L ; ACC.STRIDE 64 off on LR6 ; {{ store('LR3') }} ; INC LR2 4 ; INC LR11 4 ; INC LR5 1 ;;
    {{ store('LR4') }} ; LD.MULT.CYCLIC LR2 {{ cr.in3 }} LR0 ; INC LR3 1 ; BLT.S LR5 {{ cr.last }} cache{{h}} ;;

    SET LR12 CR0 ; INC LR4 1 ; LD.MULT R0 LR0 {{ cr.in1 }} ;;
    INC LR12 64 ; LD.MULT.CYCLIC LR0 {{ cr.tail }} LR10 ;;
    MULT.RC.VV LR10 R0 0 LR0 {{ full }} {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off on LR6 ; LD.MULT.CYCLIC LR9 {{ cr.in2 }} LR10 ;;
    MULT.RC.VE LR12 CR1 0 LR0 {{ full }} {{ cr.qf_in2 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_in3 }}.L ; ACC.STRIDE 64 off on LR0 ; {{ store('LR3') }} ;;
    {{ store('LR4') }} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR1 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ cr.rows }} ; SET LR6 CR1 ;;
    INC LR6 1 ; SET LR10 CR0 ;;
    INC LR10 128 ;;
{% for h in range(2) %}
    LD.MULT.CYCLIC LR15 {{ cr.in0 }} LR10 ;;
    {{ head(h) }}
{% if h == 0 %}
    ADD LR3 LR3 {{ cr.rows }} ; ADD LR4 LR4 {{ cr.rows }} ;;
    INC LR3 1 ; INC LR4 1 ;;
{% endif %}
{% endfor %}
    HALT ;;
