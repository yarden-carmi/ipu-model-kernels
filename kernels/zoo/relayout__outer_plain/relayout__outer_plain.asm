{# Move each input height lane across the output width rows; layouts are fixed by neighbors. #}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ; SET LR13 CR0 ;;
plane:
    SET LR10 CR0 ; SET LR11 CR0 ; SET LR12 CR0 ;;
height:
    ADD LR1 LR8 LR11 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if in0_d3 <= 128 %}
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
element_short:
{% if in0_d3 == 1 %}
    MULT.EE LR12 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ;;
{% else %}
    MULT.EE LR12 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR3 1 ; ADD LR1 LR1 {{ cr.groups }} ; LD.MULT R0 LR1 {{ cr.in0 }} ; BLT.S LR3 {{ cr.width_limit }} element_short ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
{% else %}
chunk:
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
element:
    MULT.EE LR12 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ; INC LR3 1 ; ADD LR1 LR1 {{ cr.groups }} ; LD.MULT R0 LR1 {{ cr.in0 }} ;;
    INC LR6 1 ; BLT.S LR6 {{ cr.width_limit }} more ;;
    B last ;;
more:
    BLT.S LR3 {{ cr.chunk_limit }} element ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ; SET LR3 CR0 ; B chunk ;;
last:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.width_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR9 ; INC LR9 1 ;;
{% endif %}
    INC LR10 1 ;;
    INC LR12 1 ; BLT.S LR12 {{ cr.limit128 }} no_carry ;;
    SET LR12 CR0 ; INC LR11 1 ;;
no_carry:
    BLT.S LR10 {{ cr.height_limit }} height ;;
    ADD LR8 LR8 {{ cr.plane_stride }} ; INC LR13 1 ; BLT.S LR13 {{ cr.planes }} plane ;;
    HALT ;;
