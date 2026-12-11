    SET LR0 CR0 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR3 1 ; SET LR1 CR0 ;;
batch:
    SET LR11 CR0 ; SET LR12 CR0 ;;
channel:
    SET LR2 LR4 ; SET LR13 CR0 ; SET LR14 CR0 ;;
spatial:
    SET LR8 LR12 ; SET LR5 LR2 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; INC LR8 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR8 1 ;;
{% if in0_d2 * in0_d3 <= 64 %}
dot:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.w }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.w }} ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR8 {{ cr.w }} ; INC LR8 1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ADD LR5 LR5 {{ cr.input_step }} ; INC LR6 1 ; INC LR8 1 ; BLT.S LR6 {{ cr.k_last }} dot ;;
{% else %}
{% for chunk in range((k + 127) // 128) %}
    SET LR6 CR0 ; SET LR7 CR0 ; LD.MULT R0 LR8 {{ cr.w }} ;;
    INC LR7 128 ; INC LR8 1 ;;
    SET LR9 LR8 ; INC LR8 1 ;;
    SET LR10 LR8 ; INC LR8 1 ;;
dot_{{ chunk }}:
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR6 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R1 LR9 {{ cr.w }} ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R1 LR10 {{ cr.w }} ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ADD LR5 LR5 {{ cr.input_step }} ; INC LR7 1 ; INC LR6 1 ; BLT.S LR6 {{ cr.chunk_last if chunk < (k + 127) // 128 - 1 else 'LR15' }} dot_{{ chunk }} ;;
{% endfor %}
{% endif %}
{% if out0_d3 % 128 != 0 %}
{% if out0_d3 > 128 %}
    BEQ LR14 {{ cr.height_last }} tail_row ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; INC LR14 1 ; B stored ;;
tail_row:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.height_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR14 CR0 ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endif %}
stored:
    INC LR2 1 ; INC LR13 1 ; BLT.S LR13 {{ cr.spatial_rows }} spatial ;;
    ADD LR12 LR12 {{ cr.weight_step2 }} ; INC LR11 1 ; BLT.S LR11 {{ cr.n_last }} channel ;;
    {% if in0_d0 > 1 %}
    SET LR4 LR5 ; SUB LR4 LR4 {{ cr.spatial_rows }} ;;
    INC LR1 1 ; BLT.S LR1 {{ in0_d0 - 1 }} batch ;;
    {% endif %}
    HALT ;;
