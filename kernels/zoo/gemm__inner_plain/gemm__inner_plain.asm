    SET LR0 CR0 ; SET LR5 CR0 ; SET LR15 {{ cr.batches }} ;;
    DEC LR5 1 ; SET LR12 CR0 ; SET LR6 CR0 ;;
    INC LR6 2 ;;
    {% if (k + 127) // 128 <= 4 %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    INC LR1 128 ; INC LR2 255 ; INC LR3 255 ;;
    INC LR2 1 ; INC LR3 129 ;;
    {% endif %}
batch:
    SET LR9 {{ cr.tiles }} ; SET LR4 CR0 ;;
pair:
    SET LR11 CR0 ; SET LR14 CR0 ;;
channel:
    {% if (k + 127) // 128 <= 4 %}
    INC LR4 1 ;;
    {% for i in range((k + 127) // 128) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ ['LR0','LR1','LR2','LR3'][i] }} ;;
    INC LR4 1 ;;
    {% endfor %}
    SUB LR4 LR4 {{ cr.step }} ;;
    DEC LR4 1 ;;
    {% endif %}
    SET LR8 LR12 ; SET LR13 {{ cr.batch_rows }} ;;
row:
    {% if (k + 127) // 128 <= 4 %}
    LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.full }}.L ;;
    {% for i in range((k + 127) // 128) %}
    LD.MULT R0 LR8 {{ cr.in0 }} ;;
    MULT.RC.VV {{ ['LR0','LR1','LR2','LR3'][i] }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR8 1 ;;
    {% endfor %}
    INC LR11 1 ;;
    {% else %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR11 {{ cr.full }}.L ; SET LR10 {{ cr.step }} ;;
dot:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
    LD.MULT R0 LR8 {{ cr.in0 }} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR11 {{ cr.full }}.L ; INC LR8 1 ; DEC LR10 1 ; BNE LR10 CR1 dot ;;
    SUB LR4 LR4 {{ cr.step }} ; INC LR11 1 ;;
    DEC LR4 1 ;;
    {% endif %}
    DEC LR13 1 ; BLT.S LR11 {{ cr.lanes }} no_store ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; SET LR11 CR0 ;;
no_store:
    BNE LR13 CR0 row ;;
    ADD LR4 LR4 {{ cr.step }} ; INC LR14 1 ;;
    INC LR4 1 ;;
    {% if n % 2 %}
    BEQ LR9 CR1 last_pair ;;
    {% endif %}
    BLT.S LR14 LR6 channel ;;
last_pair:
    {% if (2 * out0_d1) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    {% endif %}
    DEC LR9 1 ; BNE LR9 CR1 pair ;;
    SET LR12 LR8 ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
    HALT ;;
