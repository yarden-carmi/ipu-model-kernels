{% macro flush(mask) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ mask }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ; SET LR2 CR0 ;;
{% endmacro %}
    INC LR13 128 ; DEC LR3 1 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR14 ; SET LR15 {{ cr.dims }}.H ;;
origin:
    BLT.S LR5 {{ cr.span }}.L row ;;
    SUB LR5 LR5 {{ cr.span }}.L ; ADD LR4 LR4 {{ cr.span }}.H ; B origin ;;
row:
    SET LR6 LR4 ; SET LR7 LR5 ; SET LR12 {{ cr.outdim }}.L ;;
chunk:
    INC LR3 1 ; SET LR11 LR13 ;;
    LD.MULT R1 LR3 {{ cr.in1 }} ; ADD LR8 LR13 LR13 ;;
gather:
    SET LR9 LR7 ; SET LR10 LR6 ; BLT.S LR7 {{ cr.span }}.L block ;;
    SUB LR7 LR7 {{ cr.span }}.L ; ADD LR6 LR6 {{ cr.span }}.H ;;
    SET LR9 LR7 ; SET LR10 LR6 ;;
block:
{% if (in0_d2 + 127) // 128 <= 32 %}
{% for b in range((in0_d2 - 1) // 128) %}
    BLT.S LR9 LR13 load ;;
    DEC LR9 128 ; INC LR10 1 ;;
{% endfor %}
{% if in0_d2 <= 128 %}    B load ;;{% endif %}
{% else %}
    BLT.S LR9 LR13 load ;;
    DEC LR9 128 ; INC LR10 1 ; B block ;;
{% endif %}
load:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; ADD LR6 LR6 {{ cr.step_row }} ; ADD LR7 LR7 {{ cr.step_lane }} ; DEC LR12 1 ;;
    INC LR2 1 ; INC LR11 1 ; BNE LR2 {{ cr.outdim }}.H advance ;;
    {{ flush('CR15.L') }}
advance:
    BEQ LR12 CR0 end_row ;;
    BLT.S LR11 LR8 gather ;;
    B chunk ;;
end_row:
    DEC LR15 1 ; ADD LR5 LR5 {{ cr.dims }}.L ;;
    BNE LR15 CR0 origin ;;
    BEQ LR2 CR0 next_batch ;;
    {{ flush(cr.tail ~ '.L') }}
next_batch:
    INC LR14 1 ;;
    BLT.S LR14 {{ cr.dims }}.L batch ;;
    HALT ;;
