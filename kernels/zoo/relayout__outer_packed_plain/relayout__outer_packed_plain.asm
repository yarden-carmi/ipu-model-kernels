{% if in0_d2 <= 32 and in0_d1 <= 128 %}
{% macro slot(lane, tag) %}
    SET LR3 LR4 ; SET LR5 CR0 ; SET LR6 LR11 ;;
    DEC LR5 1 ; INC LR6 {{lane * in0_d2}} ; LD.MULT R0 LR3 {{cr.in0}} ;;
{% if in0_d1 <= 32 %}
{% for c in range(in0_d1) %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 {% if not loop.last %}; ADD LR3 LR3 {{cr.groupstride}} ; LD.MULT R0 LR3 {{cr.in0}}{% else %}; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1{% endif %} ;;
{% endfor %}
{% else %}
{{tag}}:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.groupstride}} ; INC LR5 1 ; BLT.S LR5 {{cr.channelend}} {{tag}} ; LD.MULT R0 LR3 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ;;
small_batch:
    SET LR11 CR0 ;;
small_height:
    SET LR4 LR8 ;;
    SET LR9 CR0 ;;
{% if in0_d3 // 4 %}
small_group:
{% for i in range(4) %}
    {{ slot(i, 'small_slot_' ~ i) }}
{% endfor %}
    INC LR4 1 ; INC LR9 1 ; BLT.S LR9 {{cr.widthgroups}} small_group ;;
{% endif %}
{% for i in range(in0_d3 % 4) %}
    {{ slot(i, 'small_tail_' ~ i) }}
{% endfor %}
    INC LR11 1 ; BLT.S LR11 {{cr.rows}} small_height ;;
    ADD LR8 LR8 {{cr.padrows}} ; INC LR10 1 ; BLT.S LR10 {{cr.batches}} small_batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    DEC LR2 1 ; INC LR13 126 ; INC LR14 127 ;;
batch:
    SET LR6 CR0 ; SET LR4 CR0 ; SET LR9 CR0 ;;
channel:
    ADD LR3 LR10 LR4 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    LD.MULT R0 LR3 {{cr.in0}} ;;
{% if in0_d2 // 128 %}
chunk:
    DEC LR5 1 ;;
pixel:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.groupstride}} ; INC LR5 1 ; BLT.S LR5 LR13 pixel ; LD.MULT R0 LR3 {{cr.in0}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR11 1 ; SET LR5 CR0 ; BLT.S LR11 {{cr.rows}} chunk ;;
{% endif %}
{% if in0_d2 % 128 %}
{% if in0_d2 % 128 == 1 %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ;;
{% else %}
    SET LR5 CR0 ; SET LR7 CR0 ;;
    DEC LR5 1 ;;
{% if in0_d2 % 128 >= 2 %}
    INC LR7 {{in0_d2 % 128 - 2}} ;;
{% else %}
    DEC LR7 1 ;;
{% endif %}
tail:
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; ADD LR3 LR3 {{cr.groupstride}} ; INC LR5 1 ; BLT.S LR5 LR7 tail ; LD.MULT R0 LR3 {{cr.in0}} ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR6 1 ; INC LR9 1 ; BLT.S LR6 LR14 lane_ok ;;
    SET LR6 CR0 ; INC LR4 1 ;;
lane_ok:
    BLT.S LR9 {{cr.groups}} channel ;;
    ADD LR10 LR10 {{cr.padrows}} ; INC LR8 1 ; BLT.S LR8 {{cr.batches}} batch ;;
    HALT ;;
{% endif %}
