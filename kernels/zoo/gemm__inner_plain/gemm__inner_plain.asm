{% macro mac() %}MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR8 CR0 ; SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    DEC LR2 1 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; DEC LR9 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
    SET LR7 LR1 ;;
    DEC LR7 3 ; BNE LR9 CR0 lane ;;
{% if s0_k % 128 == 1 %}
    B solo ;;
{% endif %}
    SET LR7 {{ cr.end }} ;;
    DEC LR7 2 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; B lane_loaded ;;
lane:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
lane_loaded:
    {{ mac() }} ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 LR7 lane_loaded ;;
{% if s0_k % 128 == 1 %}
    B final_mac ;;
solo:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
final_mac:
{% endif %}
    {{ mac() }} ; INC LR3 1 ; BNE LR9 CR0 chunk ;;
    SET LR11 CR0 ;;
    BEQ LR6 CR1 tmp_tail ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR11 ; B tmp_done ;;
tmp_tail:
    ACTIVATE.QUANTIZE identity {{ cr.tail }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR11 ;;
tmp_done:
    LD.MULT R1 LR11 {{ cr.tmp }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.SUB ;;
    SET LR12 CR1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR12 ;;
    LD.MULT.CYCLIC LR11 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; DEC LR6 1 ; BEQ LR6 CR1 last ;;
    LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last:
    LD.MULT.CYCLIC LR12 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
