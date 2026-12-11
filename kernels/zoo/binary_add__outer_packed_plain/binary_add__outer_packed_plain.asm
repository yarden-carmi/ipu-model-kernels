{% if in0_d2 == 512 and in0_d3 == 512 %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;;
big_plane:
    SET LR5 CR0 ; SET LR11 CR0 ;;
big_height:
    ADD LR12 LR8 LR11 ; SET LR13 CR0 ; SET LR1 LR5 ;;
    INC LR1 128 ;;
big_chunk:
    SET LR2 LR12 ; SET LR3 CR0 ; SET LR4 CR0 ;;
    DEC LR4 1 ;;
    SET LR14 CR0 ;;
    INC LR14 64 ;;
big_pair:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR6 LR2 ;;
    INC LR6 4 ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; LD.MULT R1 LR6 {{ cr.in0 }} ;;
    MULT.EE LR1 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; ADD LR2 LR2 {{ cr.pair_stride }} ; INC LR3 1 ; INC LR4 1 ;;
    BLT.S LR3 LR14 big_pair ;;
    LD.MULT R1 LR7 {{ cr.operand }} ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    MULT.VE LR6 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR13 1 ;;
    INC LR12 255 ;;
    INC LR12 255 ;;
    INC LR12 2 ;;
    BLT.S LR13 {{ cr.chunks_large }} big_chunk ;;
    INC LR5 1 ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    BLT.S LR5 LR14 big_height ;;
    SET LR5 CR0 ; INC LR11 1 ;;
    SET LR14 CR0 ;;
    INC LR14 4 ;;
    BLT.S LR11 LR14 big_height ;;
    SET LR14 CR0 ;;
    INC LR14 128 ;;
    {% for i in range(15) %} INC LR14 128 ;; {% endfor %}
    ADD LR8 LR8 LR14 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.plane_count }} big_plane ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR10 CR0 ;;
plane:
    SET LR5 CR0 ;;
height:
    SET LR2 LR8 ; SET LR3 CR0 ; SET LR4 CR0 ;;
pair:
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    MULT.EE LR5 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ;;
    ADD LR6 LR5 {{ cr.height_count }} ; INC LR4 1 ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR2 1 ; INC LR3 1 ;;
    INC LR4 1 ;;
    BLT.S LR3 {{ cr.pair_count }} pair ;;
    LD.MULT R1 LR7 {{ cr.operand }} ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    MULT.VE LR6 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.outtail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ;;
    INC LR7 1 ; INC LR5 1 ;;
    BLT.S LR5 {{ cr.height_count }} height ;;
    ADD LR8 LR8 {{ cr.pair_count }} ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.plane_count }} plane ;;
    HALT ;;
{% endif %}
