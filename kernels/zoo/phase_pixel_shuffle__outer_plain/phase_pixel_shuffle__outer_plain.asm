{% macro phase_row(a) %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    ADDB LRD0 LR7 ;;
    {% if a %}ADDBI LRD0 {{ a * s }} ;;{% endif %}
    {% if a % 2 %}ADDBI LRD2 {{ out0_d3 }} ;;{% endif %}
    SET LR11 LR10 ; SET LR13 CR0 ;;
x_loop_{{ a }}:
    LD.MULT R0 LR11 {{ cr.in0 }} ;;
    {% for b in range(s) %}
    MULT.VE LR8 CR1 0 LR8 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 7 ;;
    ADDBI LRD0 1 ; ADDBI LRD2 1 ;;
    {% endfor %}
    ADDBI LRD0 {{ -s }} ; ADD LR11 LR11 {{ cr.blocks }} ; INC LR13 1 ;;
    BLT.S LR13 LR15 x_loop_{{ a }} ;;
{% endmacro %}
    SET LR4 CR0 ; SET LR9 CR0 ;;
batch_loop:
    SET LR5 CR0 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    SET LR8 CR0 ;;
channel_loop:
    ADD LR10 LR9 LR6 ; SET LR12 CR0 ;;
y_loop:
    {% for a in range(s) %}
    {{ phase_row(a) }}
    {% if a % 2 == 1 %}
    ACTIVATE.QUANTIZE identity {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ;;
    INC LR4 1 ;;
    {% endif %}
    {% endfor %}
    ADD LR10 LR10 {{ cr.ystep }} ; INC LR12 1 ;;
    BLT.S LR12 LR14 y_loop ;;
    ADD LR7 LR7 {{ cr.phase }} ; INC LR5 1 ;;
    BLT.S LR7 {{ cr.limit }} channel_next ;;
    SET LR7 CR0 ; INC LR6 1 ;;
channel_next:
    BLT.S LR5 {{ cr.channels }} channel_loop ;;
    ADD LR9 LR9 {{ cr.batchstep }} ;;
    BLT.S LR9 {{ cr.batchend }} batch_loop ;;
    HALT ;;
