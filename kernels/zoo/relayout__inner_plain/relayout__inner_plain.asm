{% macro gather(label, count, limit, ds) %}
    SET LR7 CR0 ; SUB LR6 LR2 {{cr.chunks}} ;;
    DEC LR7 1 ;;
    LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.chunks}} ;;
{% if count > 1 and count <= 32 %}
{% for i in range(count - 1) %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.chunks}} ; INC LR7 1 ;;
{% endfor %}
{% elif count > 1 %}
{{label}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.chunks}} ; INC LR7 1 ; BLT.S LR7 {{limit}} {{label}} ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
    ACTIVATE.QUANTIZE identity {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    DEC LR12 1 ; INC LR11 125 ;;
plane:
    SET LR1 LR12 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 LR3 ;;
width:
    SET LR2 LR8 ;;
{% if in0_d2 // 128 > 0 %}
{% if in0_d2 // 128 <= 32 %}
{% for t in range(in0_d2 // 128) %}
    {{gather('gather_full_' ~ t, 128, 'LR11', cr.full)}}
{% if t + 1 < in0_d2 // 128 or in0_d2 % 128 > 0 %}
    ADD LR2 LR2 {{cr.tile_step}} ;;
{% endif %}
{% endfor %}
{% else %}
    SET LR9 {{lr.height_rows}} ; DEC LR9 1 ;;
height:
    {{gather('gather_full', 128, 'LR11', cr.full)}}
    ADD LR2 LR2 {{cr.tile_step}} ; DEC LR9 1 ; BNE LR9 CR0 height ;;
{% endif %}
{% endif %}
{% if in0_d2 % 128 > 0 %}
    {{gather('gather_tail', in0_d2 % 128, cr.tail_limit, cr.tail_ds)}}
{% endif %}
    ADD LR1 LR1 {{lr.width_skip}} ; INC.MODP2 LR4 CR1 7 ; INC LR5 1 ;;
    BNE LR4 CR0 width_next ;;
    INC LR8 1 ;;
width_next:
    BLT.S LR5 {{cr.width_limit}} width ;;
    ADD LR3 LR3 {{cr.plane}} ; ADD LR12 LR12 {{lr.height_rows}} ; INC LR13 1 ;;
    BLT.S LR13 {{cr.channels}} plane ;;
    SET LR13 CR0 ; ADD LR12 LR12 {{cr.batch_skip}} ;;
next_plane:
    INC LR10 1 ; BLT.S LR10 {{lr.batches}} plane ;;
    HALT ;;
