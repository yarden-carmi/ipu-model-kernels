    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ;;
    DEC LR7 1 ; SET LR9 {{ cr.batchcount }} ; ADD LR8 LR1 LR1 ;;
    ADD LR15 LR8 LR1 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.features }} ; SET LR14 CR0 ;;
    DEC LR14 1 ; DEC LR10 1 ;;
feature:
    SET LR12 LR5 ; SET LR13 {{ cr.positions }} ;;
    {% if k % 128 == 0 and 1 <= k // 128 <= 4 %}
    {% for slot in ['LR0', 'LR1', 'LR8', 'LR15'][:k // 128] %}
    LD.MULT.CYCLIC LR10 {{ cr.w }} {{ slot }} ; INC LR10 1 ;;
    {% endfor %}
    {% endif %}
    {% if bias %}
    LD.MULT R1 LR14 {{ cr.b }} ; INC LR14 1 ;;
    {% endif %}
tile:
    {% if bias %}
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
    {% endif %}
    SET LR2 CR0 ;;
position:
    {% if k % 128 == 0 and 1 <= k // 128 <= 4 %}
    SUB LR3 LR12 CR1 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    {% for slot in ['LR0', 'LR1', 'LR8', 'LR15'][:k // 128] %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L{% if not loop.last %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% endif %} ;;
    {% endfor %}
    {% else %}
    SUB LR3 LR12 CR1 ; SET LR4 LR10 ; SET LR8 {{ cr.chunks }} ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; DEC LR8 1 ;;
    BEQ LR8 CR0 last_chunk ;;
chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; DEC LR8 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BNE LR8 CR0 chunk ;;
last_chunk:
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L ;;
    {% endif %}
    ADD LR12 LR12 {{ cr.chunks }} ; DEC LR13 1 ; INC LR2 1 ;;
    BEQ LR13 CR0 last_tile ;;
    BLT.S LR2 LR1 position ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
    {% if not (k % 128 == 0 and 1 <= k // 128 <= 4) %}ADD LR10 LR10 {{ cr.chunks }} ; {% endif %}DEC LR11 1 ; BNE LR11 CR1 feature ;;
    ADD LR5 LR5 {{ cr.batchstep }} ; DEC LR9 1 ; BNE LR9 CR1 batch ;;
    HALT ;;
