{# Traverse the merge view in logical order while preserving its physical cursor. #}
{% macro load_weight() %}LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR12 CR0 ; SET LR14 CR0 ;;
    DEC LR5 1 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
    {{ load_weight() }} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ load_weight() }} ; SET LR2 LR8 ; SET LR3 LR11 ;;
    SET LR9 LR12 ; SET LR13 LR14 ; SET LR15 {{ cr.k }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
scalar:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; {{ load_weight() }} ; INC LR9 1 ; ADD LR2 LR2 {{ cr.pitch }} ;;
    DEC LR15 1 ; BNE LR9 {{ cr.rewind }} advance ;;
    SET LR9 CR0 ; SUB LR2 LR2 {{ cr.batch_step }} ; INC LR13 1 ;;
    INC LR3 1 ; BNE LR13 {{ cr.in0_d1 }} channel_check ;;
    SET LR13 CR0 ; SET LR3 CR0 ; ADD LR2 LR2 {{ cr.batch_step }} ;;
{% for chunk in range(((in0_d1 - 1) // 128 + 127) // 128) %}
    DEC LR2 {{ [128, (in0_d1 - 1) // 128 - chunk * 128] | min }} ;;
{% endfor %}
    B advance ;;
channel_check:
    BNE LR3 {{ cr.last_lane }} advance ;;
    SET LR3 CR0 ; INC LR2 1 ;;
advance:
    BEQ LR15 CR0 tile_done ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; B scalar ;;
tile_done:
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR8 LR2 ;;
    SET LR12 LR9 ; SET LR14 LR13 ;;
    SET LR11 LR3 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
