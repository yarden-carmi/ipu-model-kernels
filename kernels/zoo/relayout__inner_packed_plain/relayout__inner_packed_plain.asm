{# Unpack four channel slots from each packed group into channel planes. #}
{% macro chunk(slot, last) %}
    LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ;;
{% if (slot * in0_d3) % 128 + (in0_d3 % 128 if last else 128) > 128 %}
    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{cr.in0}} LR7 ;;
{% endif %}
    MULT.RC.VE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail if last else cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ; {% if (slot * in0_d3) % 128 + (in0_d3 % 128 if last else 128) <= 128 %}INC LR3 1 ; {% endif %}INC LR4 1 ;;
{% endmacro %}
{% macro slot(s, tag) %}
    SET LR3 LR1 ; SET LR4 LR2 ; SET LR6 CR0 ;;
{% if (s * in0_d3) // 128 %}    INC LR3 {{(s * in0_d3) // 128}} ;; {% endif %}
{% for x in range(s) %}    ADD LR4 LR4 {{cr.plane}} ;; {% endfor %}
{% if (s * in0_d3) % 128 %}    INC LR6 {{(s * in0_d3) % 128}} ;; {% endif %}
    DEC LR4 1 ;;
{% if in0_d3 // 128 %}
{% if in0_d3 // 128 <= 32 %}
{% for i in range(in0_d3 // 128) %}{{chunk(s, false)}}{% endfor %}
{% else %}
    SET LR5 CR0 ;;
chunk_{{tag}}_{{s}}:
    {{chunk(s, false)}}
    INC LR5 1 ; BLT.S LR5 {{cr.chunks}} chunk_{{tag}}_{{s}} ;;
{% endif %}
{% endif %}
{% if in0_d3 % 128 %}    {{chunk(s, true)}} {% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR13 CR0 ;;
    INC LR7 128 ; SET LR14 CR0 ; SET LR10 CR0 ;;
batch:
    SET LR11 LR13 ; SET LR12 LR14 ; SET LR8 CR0 ;;
pixel:
    SET LR1 LR11 ; SET LR2 LR12 ; SET LR9 CR0 ;;
{% if in0_d1 // 4 %}
group:
{% for s in range(4) %}    {{slot(s, 'full')}} {% endfor %}
    ADD LR1 LR1 {{cr.outstep}} ; INC LR9 1 ;;
    ADD LR2 LR2 {{cr.plane}} ;;
    ADD LR2 LR2 {{cr.plane}} ;;
    ADD LR2 LR2 {{cr.plane}} ;;
    ADD LR2 LR2 {{cr.plane}} ; BLT.S LR9 {{cr.channels}} group ;;
{% endif %}
{% for s in range(in0_d1 % 4) %}    {{slot(s, 'tail')}} {% endfor %}
    ADD LR11 LR11 {{cr.pixelstep}} ; INC LR8 1 ;;
    INC LR12 {{(in0_d3 + 127) // 128}} ; BLT.S LR8 {{cr.rows}} pixel ;;
    ADD LR13 LR13 {{cr.batchstep}} ; ADD LR14 LR14 LR15 ; INC LR10 1 ; BLT.S LR10 {{cr.batches}} batch ;;
    HALT ;;
