// Gather the strided view of in0 directly; in1 is in output-row order.
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR14 ; SET LR15 {{ cr.dims }}.H ;;
origin:
    BLT.S LR5 {{ cr.span }} origin_done ;;
    SUB LR5 LR5 {{ cr.span }} ; INC LR4 {{ (in0_d2 + 127) // 128 }} ; B origin ;;
origin_done:
    SET LR6 LR4 ; SET LR7 LR5 ; SET LR12 {{ cr.d2 }} ;;
chunk:
    LD.MULT R1 LR3 {{ cr.in1 }} ; SET LR11 LR13 ; SET LR2 CR0 ;;
    INC LR3 1 ;;
gather:
    BLT.S LR7 {{ cr.span }} locate ;;
    SUB LR7 LR7 {{ cr.span }} ; INC LR6 {{ (in0_d2 + 127) // 128 }} ; B gather ;;
locate:
    SET LR9 LR7 ; SET LR10 LR6 ;;
{% if (in0_d2 + 127) // 128 <= 32 %}
{% for i in range((in0_d2 - 1) // 128) %}
    BLT.S LR9 LR13 load ;;
    DEC LR9 128 ; INC LR10 1 ;;
{% endfor %}
{% else %}
lane_div:
    BLT.S LR9 LR13 load ;;
    DEC LR9 128 ; INC LR10 1 ; B lane_div ;;
{% endif %}
load:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; ADD LR6 LR6 {{ cr.step_row }} ; ADD LR7 LR7 {{ cr.step_lane }} ; DEC LR12 1 ;;
    INC LR2 1 ; INC LR11 1 ;;
    BEQ LR12 CR0 tail ;;
    BLT.S LR2 LR13 gather ;;
    SET LR8 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; B chunk ;;
tail:
    SET LR8 LR1 ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR8 ; DEC LR15 1 ; ADD LR5 LR5 {{ cr.dims }}.L ;;
    BNE LR15 CR0 origin ;;
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.dims }}.L batch ;;
    HALT ;;
