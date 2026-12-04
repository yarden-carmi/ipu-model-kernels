{% macro gather(name, xptr, lane, adjacent, slot) %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 {{ lane }} ; SET LR5 CR0 ;;
    SET LR6 CR0 ; SET LR7 {{ cr.pitch }} ; SET LR14 CR0 ;;
    {% if in0_d2 == 1 %}SET LR7 CR0 ;;{% endif %}
gather_{{ name }}:
    ADD LR15 {{ 'LR6' if adjacent else 'LR5' }} {{ xptr }} ;;
    LD.MULT R0 LR15 {{ cr.in0 }} ;;
    MULT.EE LR4 {{ cr.two }} 0 LR0 {{ cr.yvalid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    ADDBI LRD2 1 ;;
    {% if adjacent %}
    ADD LR15 LR7 {{ xptr }} ;;
    LD.MULT R0 LR15 {{ cr.in0 }} ;;
    {% endif %}
    MULT.EE LR4 {{ cr.two }} 0 LR0 {{ cr.yvalid }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    ADDBI LRD2 1 ; SET LR6 LR5 ; ADD LR5 LR5 {{ cr.pitch }} ;;
    INC LR14 1 ;;
    ADD LR7 LR5 {{ cr.pitch }} ;;
    SET LR15 LR14 ;;
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.in0_d2 }} next_{{ name }} ;;
    SET LR7 LR5 ;;
next_{{ name }}:
    BLT.S LR14 {{ cr.in0_d2 }} gather_{{ name }} ;;
    SET LR15 CR0 ;;
    {% if slot %}INC LR15 {{ slot }} ;;{% endif %}
    ACTIVATE.QUANTIZE identity {{ cr.yvalid }}.L {{ cr.qf_in0 }}.L {{ cr.scratch }} LR15 ;;
{% endmacro %}
{% macro output_column(name, mainhalf, neighborhalf, delta) %}
    SET LR10 LR8 ;;
    {% if delta == -1 %}
    BEQ LR8 CR0 ready_{{ name }} ;;
    DEC LR10 1 ;;
    BEQ CR0 CR0 ready_{{ name }} ;;
    {% elif delta == 1 %}
    INC LR10 1 ;;
    BLT.S LR10 {{ cr.pairs }} ready_{{ name }} ;;
    SET LR10 LR8 ;;
    {% endif %}
ready_{{ name }}:
    SET LR9 CR0 ;;
channel_{{ name }}:
    SET LR11 LR9 ; SET LR12 LR9 ;;
    {% if mainhalf %}INC LR11 64 ;;{% endif %}
    {% if neighborhalf %}INC LR12 64 ;;{% endif %}
    {% if delta != 0 %}
    BNE LR10 LR8 lanes_ready_{{ name }} ;;
    SET LR12 LR11 ;;
lanes_ready_{{ name }}:
    {% endif %}
    {{ gather(name ~ '_c', 'LR8', 'LR11', false, 0) }}
    {{ gather(name ~ '_v', 'LR8', 'LR11', true, 1) }}
    {{ gather(name ~ '_h', 'LR10', 'LR12', false, 2) }}
    {{ gather(name ~ '_d', 'LR10', 'LR12', true, 3) }}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    INC LR1 128 ;;
    ADD LR2 LR1 LR1 ;;
    ADD LR3 LR2 LR1 ;;
    LD.MULT.CYCLIC LR0 {{ cr.scratch }} LR0 ;;
    SET LR15 CR1 ;; LD.MULT.CYCLIC LR15 {{ cr.scratch }} LR1 ;;
    INC LR15 1 ;; LD.MULT.CYCLIC LR15 {{ cr.scratch }} LR2 ;;
    INC LR15 1 ;; LD.MULT.CYCLIC LR15 {{ cr.scratch }} LR3 ;;
    MULT.RC.VE LR3 {{ cr.w1 }} 0 LR0 {{ cr.yvalid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR2 {{ cr.w3 }} 0 LR0 {{ cr.yvalid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR1 {{ cr.w3 }} 0 LR0 {{ cr.yvalid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    MULT.RC.VE LR0 {{ cr.w9 }} 0 LR0 {{ cr.yvalid }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    SET LR15 LR13 ;; INC LR15 4 ;;
    ACTIVATE.QUANTIZE identity {{ cr.yvalid }}.L {{ cr.qf_out0 }}.L {{ cr.scratch }} LR15 ;;
    INC LR13 1 ; INC LR9 1 ;;
    BLT.S LR9 {{ cr.channels }} channel_{{ name }} ;;
{% endmacro %}
    SET LR8 CR0 ; SET LR13 CR0 ;;
columns:
    {{ output_column('left_even', false, true, -1) }}
    {{ output_column('right_even', false, true, 0) }}
    {{ output_column('left_odd', true, false, 0) }}
    {{ output_column('right_odd', true, false, 1) }}
    INC LR8 1 ;;
    BLT.S LR8 {{ cr.pairs }} columns ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR13 CR0 ;;
    SET LR7 {{ cr.pairs }} ;; ADD LR7 LR7 LR7 ;; ADD LR7 LR7 LR7 ;;
    SET LR8 {{ cr.in0_d2 }} ;; ADD LR8 LR8 LR8 ;;
transpose_channel:
    SET LR10 CR0 ;;
transpose_row:
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ;;
    SET LR4 LR10 ; SET LR5 LR9 ; SET LR6 CR0 ;;
    INC LR5 4 ;;
transpose_column:
    LD.MULT R0 LR5 {{ cr.scratch }} ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.yvalid }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    INC LR4 1 ; ADDBI LRD2 64 ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.yvalid }}.L {{ cr.qf_out0 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ;;
    DEC LR4 1 ; ADDBI LRD2 -63 ;;
    ADD LR5 LR5 {{ cr.channels }} ; INC LR6 1 ;;
    BLT.S LR6 LR7 transpose_column ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.yvalid }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR13 ;;
    INC LR13 1 ; INC LR10 2 ;;
    BLT.S LR10 LR8 transpose_row ;;
    INC LR9 1 ;;
    BLT.S LR9 {{ cr.channels }} transpose_channel ;;
    HALT ;;
