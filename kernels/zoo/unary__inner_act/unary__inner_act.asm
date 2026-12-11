{# Gather channel scalars from the input's spatial rows. #}
    DEC LR2 1 ;;
batch:
    SET LR6 CR0 ;;
row:
    SET LR7 CR0 ; SET LR4 CR0 ;;
pixel:
    SET LR11 CR0 ; SET LR12 LR9 ;;
    {% if in0_d1 <= 128 %}
    SUB LR12 LR12 {{ cr.stride }} ;;
    {% else %}
    DEC LR11 1 ;;
    {% endif %}
group:
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
channel:
    {% if in0_d1 <= 128 %}
    LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.stride }} ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 ; INC LR11 1 ; BLT.S LR11 {{ cr.channels_end }} channel ;;
    {% else %}
    SET LR1 LR12 ;;
    LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.stride }} ;;
    MULT.EE LR4 CR1 0 LR0 {{ cr.out_full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR5 {{ cr.one }}.L ; INC LR5 1 ; INC LR11 1 ;;
    BNE LR11 {{ cr.channels_end }} notlast ;;
    B storelast ;;
notlast:
    BNE LR5 {{ cr.gather_full_loop }} channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.out_full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; B group ;;
storelast:
    {% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.channel_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ; INC LR2 1 ; INC LR4 1 ; INC LR7 1 ;;
    BNE LR4 {{ cr.gather_full_end }} nowrap ;;
    SET LR4 CR0 ; INC LR9 1 ;;
nowrap:
    BNE LR7 {{ cr.width }} pixel ;;
    {% if in0_d3 % 128 %}
    INC LR9 1 ;;
    {% endif %}
    INC LR6 1 ;;
    BNE LR6 {{ cr.height }} row ;;
    ADD LR9 LR9 {{ cr.batch_stride }} ; INC LR8 1 ;;
    BNE LR8 LR15 batch ;;
    HALT ;;
