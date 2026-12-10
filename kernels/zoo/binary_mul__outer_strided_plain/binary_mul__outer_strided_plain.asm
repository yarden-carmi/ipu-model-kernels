    SET LR0 CR0 ; SET LR1 CR0 ; SET LR11 CR0 ;;
    DEC LR1 1 ; SET LR12 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR15 LR12 ; SET LR9 CR0 ;;
channel:
    SET LR2 LR15 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% for block in range(4) %}
    {% for j in range(32) %}
    MULT.RC.VE LR0 {{ cr.scalar }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; ADD LR2 LR2 {{ cr.chunks }} ; {% if block or j %}ADDBI LRD6 1 ; {% endif %}LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ;;
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.active }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; SET LR6 CR0 ; SET LR7 CR0 ;;
    {% for block in range((out0_d1 * out0_d3 - 128 + 31) // 32) %}
    {% for j in range([32, out0_d1 * out0_d3 - 128 - block * 32]|min) %}
    MULT.RC.VE LR0 {{ cr.scalar }} 0 LR0 {{ cr.active }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ; {% if block or j %}ADDBI LRD6 1 ; {% endif %}{% if block * 32 + j < out0_d1 * out0_d3 - 129 %}ADD LR2 LR2 {{ cr.chunks }} ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0{% endif %} ;;
    {% endfor %}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; ADDBI LRD4 1 ; INC LR10 1 ;;
    INC LR9 1 ; BNE LR10 {{ cr.lanes }} no_wrap ;;
    SET LR10 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    INC LR15 1 ;;
no_wrap:
    BLT.S LR9 {{ cr.channels }} channel ;;
    ADD LR12 LR12 {{ cr.batch_stride }} ; INC LR11 1 ; BLT.S LR11 {{ cr.batches }} batch ;;
    HALT ;;
