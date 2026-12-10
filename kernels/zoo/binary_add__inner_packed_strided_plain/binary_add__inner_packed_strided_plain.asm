// Gather the transposed view from the packed stored tensor.
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR14 CR0 ;;
    INC LR13 128 ;;
batch:
    SET LR4 CR0 ; SET LR5 LR14 ; SET LR15 {{ cr.dims }}.H ;;
origin:
    BLT.S LR5 {{ cr.span }} origin_done ;;
    SUB LR5 LR5 {{ cr.span }} ; INC LR4 1 ; B origin ;;
origin_done:
    SET LR6 LR4 ; SET LR7 LR5 ; SET LR12 {{ cr.d2 }} ;;
chunk:
    LD.MULT R1 LR3 {{ cr.in1 }} ; SET LR11 LR13 ; SET LR2 CR0 ;;
    INC LR3 1 ;;
gather:
    BLT.S LR7 {{ cr.span }} locate ;;
    SUB LR7 LR7 {{ cr.span }} ; INC LR6 1 ; B gather ;;
locate:
    // LR6 is the stored row index, LR7 its column.
    SET LR9 LR6 ; SET LR10 CR0 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
    ADD LR8 LR8 LR8 ;;
    ADD LR8 LR8 LR8 ;;
    ADD LR8 LR8 LR8 ;;
group:
    BLT.S LR9 LR8 group_done ;;
    SUB LR9 LR9 LR8 ; ADD LR10 LR10 {{ cr.group_rows }} ; B group ;;
group_done:
    // packed slot's word offset = LR9 * in0_d2 + LR7
{% if in0_d2 % 128 == 0 %}
    SET LR8 LR9 ; SET LR9 LR7 ;;
{% for bit in range(8) %}
{% if ((in0_d2 // 128) // (2 ** bit)) % 2 %}
    ADD LR10 LR10 LR8 ;;
{% endif %}
{% if bit < 7 %}
    ADD LR8 LR8 LR8 ;;
{% endif %}
{% endfor %}
{% else %}
    SET LR8 LR9 ; SET LR9 LR7 ;;
{% for bit in range(14) %}
{% if (in0_d2 // (2 ** bit)) % 2 %}
    ADD LR9 LR9 LR8 ;;
{% endif %}
{% if bit < 13 %}
    ADD LR8 LR8 LR8 ;;
{% endif %}
{% endfor %}
{% endif %}
lane_div:
{% if in0_d2 % 128 == 0 and in0_d2 <= 4096 %}
{% for i in range(in0_d2 // 128 - 1) %}
    BLT.S LR9 LR13 load ;;
    DEC LR9 128 ; INC LR10 1 ;;
{% endfor %}
{% else %}
    BLT.S LR9 LR13 load ;;
    DEC LR9 128 ; INC LR10 1 ; B lane_div ;;
{% endif %}
load:
    LD.MULT R0 LR10 {{ cr.in0 }} ;;
    MULT.EE LR9 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.scalar }}.L ;;
    MULT.EE LR11 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; AGG.SUM LR2 {{ cr.scalar }}.L ; ADD LR6 LR6 {{ cr.steps }}.H ; ADD LR7 LR7 {{ cr.steps }}.L ; DEC LR12 1 ;;
    INC LR2 1 ; INC LR11 1 ; BEQ LR12 CR0 tail ;;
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
