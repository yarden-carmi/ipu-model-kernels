{# Transpose channel lanes into width lanes, preserving the neighbours' layouts. #}
{% macro gather(n, tag, mask) %}
    SET LR1 LR11 ; SET LR12 CR0 ; LD.MULT R0 LR11 {{cr.in0}} ;;
    DEC LR12 1 ;;
{% if n > 1 %}
{% if n <= 32 %}
{% for i in range(n - 1) %}
    MULT.EE LR7 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR12 {{cr.one}}.L ; LD.MULT R0 LR1 {{cr.in0}} ; ADD LR1 LR1 {{cr.cchunks}} ; INC LR12 1 ;;
{% endfor %}
{% else %}
    SET LR13 CR0 ;;
    INC LR13 {{n - 3}} ;;
gather_{{tag}}:
    MULT.EE LR7 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR12 {{cr.one}}.L ; LD.MULT R0 LR1 {{cr.in0}} ; ADD LR1 LR1 {{cr.cchunks}} ; INC LR12 1 ; BLT.S LR12 LR13 gather_{{tag}} ;;
{% endif %}
{% endif %}
    MULT.EE LR7 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR12 {{cr.one}}.L ; INC LR12 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{mask}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ; SET LR3 CR0 ;;
batch:
    SET LR9 LR8 ; SET LR4 CR0 ; SET LR7 CR0 ;;
channel:
    SET LR10 LR9 ; SET LR5 CR0 ;;
height:
    SET LR11 LR10 ; SET LR6 CR0 ;;
{% if in0_d3 // 128 %}
width:
    {{gather(128, 'full', cr.full)}}
    ADD LR11 LR11 {{cr.chunkstep}} ; INC LR6 1 ; BLT.S LR6 {{cr.widthgroups}} width ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{gather(in0_d3 % 128, 'tail', cr.outtail)}}
{% endif %}
    ADD LR10 LR10 {{cr.rowstep}} ; INC LR5 1 ; BLT.S LR5 {{lr.height}} height ;;
    INC LR7 1 ; INC LR4 1 ; BLT.S LR7 {{cr.lanemax}} channel_continue ;;
    SET LR7 CR0 ; INC LR9 1 ;;
channel_continue:
    BLT.S LR4 {{lr.channel_count}} channel ;;
    ADD LR8 LR8 {{cr.batchstep}} ; INC LR3 1 ; BLT.S LR3 {{cr.batches}} batch ;;
    HALT ;;
