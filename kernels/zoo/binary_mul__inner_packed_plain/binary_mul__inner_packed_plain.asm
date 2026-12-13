{% if broadcast in ['col', 'row'] and in0_d3 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR7 CR0 ; SET LR12 CR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ; DEC LR12 1 ;;
col_channel:
{% if broadcast == 'col' %}
    LD.MULT R0 LR13 {{ cr.in1 }} ; SET LR4 CR0 ;;
{% else %}
    SET LR4 CR0 ;;
{% endif %}
col_x:
    SET LR5 CR0 ; SET LR6 LR1 ; SET LR15 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; ADDB LRD8 LR2 ;;
    ADDB LRD8 LR4 ;;
{% if broadcast == 'row' %}
    SET LR13 CR0 ; SET LR7 LR4 ;;
{% endif %}
col_y:
{% if broadcast == 'row' %}
    LD.MULT R0 LR13 {{ cr.in1 }} ;;
{% endif %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    MULT.RC.VE LR0 LR7 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; ADD LR6 LR6 {{ cr.blocks }} {% if broadcast == 'row' %}; INC LR13 1{% endif %} ;;
    ADDBI LRD10 1 ; BEQ LR5 {{ cr.lastblock }} col_last ;;
    BEQ LR15 {{ cr.height }} col_full ;;
    INC LR5 1 ; INC LR15 1 ; B col_y ;;
col_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ; INC LR5 1 ; SET LR15 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ; B col_y ;;
col_last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; INC LR12 1 ;;
    BLT.S LR4 {{ cr.width }} col_next_x ;;
    BEQ LR3 {{ cr.blockpitch }} col_done ;;
    INC LR3 1 ; INC LR14 1 ;;
{% if broadcast == 'col' %}
    INC LR7 1 ; BLT.S LR7 {{ cr.height }} col_scalar_ok ;;
    SET LR7 CR0 ; INC LR13 1 ;;
col_scalar_ok:
{% endif %}
    BLT.S LR14 {{ cr.pack }} col_same_pack ;;
    SET LR14 CR0 ; SET LR2 CR0 ; INC LR1 1 ; B col_channel ;;
col_same_pack:
    ADD LR2 LR2 {{ cr.width }} ;;
    INC LR2 1 ; B col_channel ;;
col_next_x:
    INC LR4 1 ; B col_x ;;
col_done:
    HALT ;;
{% elif out0_d2 == 1 and out0_d1 <= 128 and out0_d3 <= 128 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ;;
    LD.MULT R0 LR0 {{ cr.in1 }} ;;
small_channel:
    LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; SET LR3 CR0 ;;
small_column:
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; ADDB LRD4 LR3 ;;
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 7 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR3 1 ; BLT.S LR3 {{ cr.width }} small_column ;;
    INC LR2 1 ; BLT.S LR2 {{ cr.remainder }} small_channel ;;
    HALT ;;
{% else %}
    SET LR1 CR0 ; SET LR7 CR0 ;;
    DEC LR1 1 ;;
    SET LR12 CR0 ; SET LR14 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ;;
y_loop:
    SET LR13 CR0 ;;
x_loop:
    SET LR5 LR7 ; SET LR6 CR0 ;;
block_loop:
    LD.MULT R0 LR6 {{ cr.in1 }} ; SET LR2 CR0 ; SET LR0 LR5 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; ADDB LRD8 LR3 ;;
    SET LR15 CR0 ;;
    INC LR15 128 ;;
{% if out0_d1 % 128 %}
    BLT.S LR6 {{ cr.lastblock }} prepare ;;
    SET LR15 {{ cr.remainder }} ;;
{% endif %}
prepare:
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    ADD LR0 LR0 {{ cr.pitch }} ; DEC LR15 2 ;;
    BLT.S LR15 CR0 final_gather ;;
gather:
    MULT.RC.VE LR4 LR2 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ; LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR4 ;;
    ADD LR0 LR0 {{ cr.pitch }} ; ADDBI LRD10 1 ; INC LR2 1 ; BLT.S LR2 LR15 gather ;;
final_gather:
    MULT.RC.VE LR4 LR2 0 LR4 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 7 ;;
{% if out0_d1 % 128 %}
    BLT.S LR6 {{ cr.lastblock }} store_full ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR6 1 ;;
    B stored ;;
store_full:
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; INC LR6 1 ;;
{% if out0_d1 % 128 %}
stored:
{% endif %}
    ADD LR5 LR5 {{ cr.blockpitch }} ; BLT.S LR6 {{ cr.blocks }} block_loop ;;
    INC LR3 1 ; INC LR13 1 ;;
    BLT.S LR13 {{ cr.width }} x_loop ;;
    INC LR12 1 ; INC LR14 1 ;;
    BGE.S LR12 {{ cr.height }} finished ;;
    BLT.S LR14 {{ cr.pack }} y_loop ;;
    SET LR14 CR0 ; SET LR3 CR0 ; INC LR7 1 ;;
    BLT.S LR12 {{ cr.height }} y_loop ;;
finished:
    HALT ;;
{% endif %}
