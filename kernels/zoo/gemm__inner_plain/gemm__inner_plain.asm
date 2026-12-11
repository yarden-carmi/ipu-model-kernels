{% macro load(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro mac(slot, scalar, first=false) %}MULT.RC.VE {{ slot }} {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
    SET LR0 CR0 ; SET LR1 {{ cr.width }} ; SET LR5 CR0 ;;
    SET LR8 CR0 ; SET LR10 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR6 LR15 ;;
    DEC LR4 1 ;;
tile:
    {{ load('LR0') }} ; SET LR2 LR8 ; SET LR9 {{ cr.chunks }} ;;
    {{ mac('LR0', 'CR1', true) }} ; {{ load('LR1') }} ;;
    {{ mac('LR1', 'CR1') }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
chunk:
    {{ load('LR0') }} ; SET LR7 {{ cr.full_end }} ; SET LR3 CR0 ;;
    DEC LR9 1 ; BNE LR9 CR1 loop_lane ;;
    SET LR7 {{ cr.end }} ;;
loop_lane:
    {{ mac('LR0', 'LR3') }} ; {{ load('LR1') }} ;;
    {{ mac('LR1', 'LR11') }} ; {{ load('LR0') }} ; SET LR11 LR3 ; INC LR3 1 ; BLT.S LR3 LR7 loop_lane ;;
    {{ mac('LR0', 'LR3') }} ; {{ load('LR1') }} ; BEQ LR9 CR0 finish_tile ;;
    {{ mac('LR1', 'LR3') }} ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ; B chunk ;;
finish_tile:
    {{ mac('LR1', 'LR3') }} ;;
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD ;;
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; ADD LR8 LR8 {{ cr.chunks }} ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
