{% set chunks = (s0_k + 127) // 128 %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    SET LR8 {{ cr.rows }} ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
tile:
    SET LR6 LR5 ; SET LR3 CR0 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% for j in range(chunks) %}
{% set count = [128, s0_k - 128*j] | min %}
    LD.MULT R0 LR6 {{ cr.in0 }} ; SET LR3 CR0 ; SET LR9 CR0 ;;
{% if count > 2 %}
    INC LR9 {{ count - 3 }} ; DEC LR3 1 ; SET LR10 CR0 ;;
    INC LR10 {{ count - 1 }} ;;
lane_{{ j }}:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; BLT.S LR3 LR9 lane_{{ j }} ;;
{% elif count == 2 %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR10 CR1 ;;
{% endif %}
    MULT.RC.VE LR0 {{ 'LR10' if count > 1 else 'LR3' }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR4 1 ; INC LR6 1{% if not loop.last %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0{% endif %} ;;
{% endfor %}
    SET LR10 CR0 ; ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_in1 }}.L {{ cr.tmp }} LR10 ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.in1 }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ;;
    BEQ LR11 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; DEC LR11 1 ;;
    INC LR7 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; SET LR5 LR6 ; DEC LR8 1 ;;
    INC LR7 1 ; BNE LR8 CR0 row ;;
    HALT ;;
