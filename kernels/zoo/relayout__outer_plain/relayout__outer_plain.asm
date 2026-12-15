{% if in0_d0 == 1 and in0_d2 <= 64 and in0_d3 % 2 == 0 %}
{% macro part(label) %}
    LD.MULT R0 LR6 {{cr.in0}} ;;
{% if in0_d2 > 32 %}
    SET LR9 CR0 ;;
    DEC LR9 1 ;;
{% endif %}
{% if in0_d2 > 1 and in0_d2 <= 32 %}
{% for i in range(in0_d2 - 1) %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.chunks}} ; INC LR7 1 ;;
{% endfor %}
{% elif in0_d2 > 32 %}
{{label}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; LD.MULT R0 LR6 {{cr.in0}} ; ADD LR6 LR6 {{cr.chunks}} ; INC LR7 1 ; INC LR9 1 ; BLT.S LR9 {{cr.tail_limit}} {{label}} ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR7 {{cr.one}}.L ; INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR4 CR0 ; SET LR13 CR0 ;;
    DEC LR1 1 ;;
packed_channel:
    SET LR8 LR3 ; SET LR5 CR0 ;;
packed_pair:
    SET LR7 CR0 ; SET LR6 LR8 ;;
    DEC LR7 1 ;;
    {{part('packed_first')}}
    ADD LR6 LR8 {{cr.plane}} ;;
    {{part('packed_second')}}
    ACTIVATE.QUANTIZE identity {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; ADD LR8 LR8 {{cr.plane}} ; INC LR5 1 ;;
    ADD LR8 LR8 {{cr.plane}} ; BLT.S LR5 {{cr.batch_skip}} packed_pair ;;
    INC.MODP2 LR4 CR1 7 ; INC LR13 1 ;;
    BNE LR4 CR0 packed_next ;;
    INC LR3 1 ;;
packed_next:
    BLT.S LR13 {{cr.channels}} packed_channel ;;
    HALT ;;
{% else %}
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
    SET LR1 LR12 ; SET LR5 CR0 ;;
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
    ADD LR1 LR1 {{lr.width_skip}} ; ADD LR8 LR8 {{cr.plane}} ; INC LR5 1 ;;
width_next:
    BLT.S LR5 {{cr.width_limit}} width ;;
    INC.MODP2 LR4 CR1 7 ; ADD LR12 LR12 {{lr.height_rows}} ; INC LR13 1 ;;
    BNE LR4 CR0 channel_next ;;
    INC LR3 1 ;;
channel_next:
    BLT.S LR13 {{cr.channels}} plane ;;
    SET LR13 CR0 ; ADD LR12 LR12 {{cr.batch_skip}} ;;
next_plane:
    INC LR10 1 ; BLT.S LR10 {{lr.batches}} plane ;;
    HALT ;;
{% endif %}
