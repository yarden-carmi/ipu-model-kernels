    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR13 {{ in0_d1 }} ;;
plane:
    SET LR2 LR1 ; SET LR9 CR0 ;;
height:
    SET LR15 CR0 ; INC LR9 1 ;;
    INC LR15 128 ;;
{% if in0_d2 % 128 %}
    BLT.S LR9 {{ cr.hchunks }} full_height ;;
    SET LR15 CR0 ;;
    INC LR15 {{ in0_d2 % 128 }} ;;
full_height:
{% endif %}
    DEC LR15 1 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR10 CR0 ; ADD LR7 LR12 LR9 ;;
    DEC LR7 1 ;;
column:
    ADD LR3 LR2 LR10 ; SET LR6 CR0 ; SET LR11 LR4 ;;
    INC LR11 128 ; DEC LR6 1 ;;
row:
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR6 1 ;;
    MULT.EE LR4 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.masks }}.L ; LD.MULT R1 LR3 {{ cr.operand }} ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_operand }}.L ; AGG.SUM LR6 {{ cr.masks }}.L ; ADD LR3 LR3 {{ cr.chunks }} ; BLT.S LR6 LR15 row ;;
{% if in0_d2 > 128 and in0_d2 % 128 %}
    BLT.S LR9 {{ cr.hchunks }} store_full ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.masks }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR4 1 ; INC LR5 1 ;;
{% if in0_d2 > 128 and in0_d2 % 128 %}
    BEQ CR0 CR0 stored ;;
store_full:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR4 1 ; INC LR5 1 ;;
stored:
{% endif %}
    ADD LR7 LR7 {{ cr.outstride }} ; SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR4 LR6 width_check ;;
    SET LR4 CR0 ; INC LR10 1 ;;
width_check:
    BLT.S LR5 {{ cr.width }} column ;;
{% if in0_d3 % 128 == 0 %}
    DEC LR10 1 ;;
{% endif %}
    SUB LR2 LR3 LR10 ; BLT.S LR9 {{ cr.hchunks }} height ;;
    ADD LR1 LR1 {{ cr.plane_rows }} ; ADD LR12 LR12 {{ cr.hchunks }} ; INC LR8 1 ;;
    BLT.S LR8 LR13 same_batch ;;
    ADD LR12 LR12 LR14 ; INC LR13 {{ in0_d1 }} ;;
same_batch:
    BLT.S LR8 {{ cr.planes }} plane ;;
    HALT ;;
