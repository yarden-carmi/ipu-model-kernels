// Dyadic reflected-corner interpolation, with channel vectors in lanes.
{% macro point() %}
    LD.MULT R0 LR3 {{ cr.in0 }} ; ADD LR10 LR2 LR11 ;;
    MULT.VE LR0 {{ cr.w9 }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.w3 }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.w3 }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ADD LR10 LR2 LR12 ;;
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.VE LR0 {{ cr.w1 }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
{% macro row(tag) %}
    SET LR3 LR1 ; SET LR6 {{ cr.in0_d3 }} ; SET LR11 CR0 ;;
x_{{ tag }}:
    SET LR12 LR11 ; BEQ LR6 {{ cr.in0_d3 }} left_{{ tag }} ;;
    DEC LR12 1 ;;
left_{{ tag }}:
    ADD LR4 LR1 LR12 ;;
    {{ point() }}
    SET LR12 LR11 ; BEQ LR6 CR1 right_{{ tag }} ;;
    INC LR12 1 ;;
right_{{ tag }}:
    ADD LR4 LR1 LR12 ;;
    {{ point() }}
    INC LR3 1 ; INC LR11 1 ; DEC LR6 1 ;;
    BNE LR6 CR0 x_{{ tag }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR13 {{ cr.in0_d0 }} ;;
batch:
    SET LR7 {{ cr.in0_d2 }} ;;
y_loop:
    SET LR2 LR1 ; BEQ LR7 {{ cr.in0_d2 }} top ;;
    SUB LR2 LR1 {{ cr.in0_d3 }} ;;
top:
    {{ row('top') }}
    SET LR2 LR1 ; BEQ LR7 CR1 bottom ;;
    ADD LR2 LR1 {{ cr.in0_d3 }} ;;
bottom:
    {{ row('bottom') }}
    ADD LR1 LR1 {{ cr.in0_d3 }} ; DEC LR7 1 ;;
    BNE LR7 CR0 y_loop ;;
    DEC LR13 1 ;;
    BNE LR13 CR0 batch ;;
    HALT ;;
