{% macro padding(repeat=false) %}
{% for z in range(4) %}
    MULT.RC.VE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.zero}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 {% if repeat and z == 3 %}; INC LR3 1 ; BLT.S LR3 {{cr.items}} copy{% endif %} ;;
{% endfor %}
{% endmacro %}
{# Full-width items are already contiguous within each batch. #}
{% if in0_d2 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ;;
batch_copy:
    SET LR3 CR0 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
copy:
{% if in0_d2 // 128 <= 32 %}
{% for i in range(in0_d2 // 128) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ;;
{% endfor %}
{% else %}
    SET LR5 CR0 ;;
full_chunk:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 {{cr.chunks}} full_chunk ;;
{% endif %}
    {{padding(true)}}
    ADD LR1 LR1 {{cr.padrows}} ; INC LR10 1 ; BLT.S LR10 {{cr.batches}} batch_copy ;;
    HALT ;;
{% else %}
{# Unpack each group of sixteen contiguous items into padded output rows. #}
{% macro chunk(s, last) %}
    LD.MULT.CYCLIC LR3 {{cr.in0}} LR0 ;;
{% if (s * in0_d2) % 128 + (in0_d2 % 128 if last else 128) > 128 %}
    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{cr.in0}} LR7 ;;
{% endif %}
    MULT.RC.VE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail if last else cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR3 1 ; INC LR2 1 ;;
{% endmacro %}
{% macro slot(s, tag) %}
    SET LR3 LR1 ; SET LR6 CR0 ;;
{% if (s * in0_d2) // 128 %}    INC LR3 {{(s * in0_d2) // 128}} ;; {% endif %}
{% if (s * in0_d2) % 128 %}    INC LR6 {{(s * in0_d2) % 128}} ;; {% endif %}
{% if in0_d2 // 128 <= 32 %}
{% for i in range(in0_d2 // 128) %}    {{chunk(s, false)}} {% endfor %}
{% else %}
    SET LR5 CR0 ;;
chunk_{{tag}}_{{s}}:
    {{chunk(s, false)}}
    INC LR5 1 ; BLT.S LR5 {{cr.chunks}} chunk_{{tag}}_{{s}} ;;
{% endif %}
{% if in0_d2 % 128 %}    {{chunk(s, true)}} {% endif %}
    {{padding()}}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR7 CR0 ; DEC LR2 1 ; SET LR10 CR0 ;;
    INC LR7 128 ;;
batch:
    SET LR9 CR0 ;;
{% if in0_d1 // 16 %}
group:
{% for s in range(16) %}    {{slot(s, 'full')}} {% endfor %}
    ADD LR1 LR1 {{cr.groupstride}} ; INC LR9 1 ; BLT.S LR9 {{cr.groups}} group ;;
{% endif %}
{% for s in range(in0_d1 % 16) %}    {{slot(s, 'tail')}} {% endfor %}
{% if in0_d1 % 16 %}    ADD LR1 LR1 {{cr.groupstride}} ;; {% endif %}
    INC LR10 1 ; BLT.S LR10 {{cr.batches}} batch ;;
    HALT ;;
{% endif %}
