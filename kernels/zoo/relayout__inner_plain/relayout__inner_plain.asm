{# A singleton feature row needs only one load per input chunk. #}
{% if in0_d1 == 1 %}
{% macro single_chunk(n, label) %}
    SET LR3 CR0 ; SET LR14 CR0 ; LD.MULT R0 LR6 {{cr.in0}} ;;
    DEC LR3 1 {% if n // 2 > 1 %}; INC LR14 {{n // 2 - 1}}{% endif %} ;;
{% if n // 2 %}
{{label}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR0 {{cr.one}}.L ; INC LR3 1 ;;
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR15 {{cr.one}}.L ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.two}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR13 1 {% if n // 2 > 1 %}; BLT.S LR13 LR14 {{label}}{% endif %} ;;
{% endif %}
{% if n % 2 %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR0 {{cr.one}}.L ; INC LR3 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.one}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR6 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ; SET LR15 CR1 ;;
single_outer:
    {% if in0_d2 // 128 %}
    SET LR12 CR0 ;;
single_full:
    SET LR13 CR0 ;;
    {{single_chunk(128, 'single_lane')}}
    INC LR12 1 ; BLT.S LR12 {{cr.chunks_last}} single_full ;;
    {% endif %}
    {% if in0_d2 % 128 %}
    SET LR13 CR0 ;;
    {{single_chunk(in0_d2 % 128, 'single_tail')}}
    {% endif %}
    INC LR11 1 ; BLT.S LR11 {{cr.outer_last}} single_outer ;;
    HALT ;;
{% elif in0_d1 <= 64 %}
{# Two consecutive last-axis items share one output row. #}
{% macro gather(label) %}
    SET LR1 LR6 ; SET LR5 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{{label}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 ; ADD LR1 LR1 {{cr.input_pitch}} ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR5 LR13 {{label}} ;;
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ;;
{% endmacro %}
{% macro packed_chunk(n, label) %}
    SET LR3 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    {% if n // 2 > 1 %}INC LR14 {{n // 2 - 1}} ;;{% endif %}
    {% if n // 2 %}
{{label}}_pair:
    SET LR4 CR0 ;; DEC LR4 1 ;;
    {{gather(label ~ '_first')}}
    INC LR3 1 ;;
    {{gather(label ~ '_second')}}
    INC LR3 1 ; INC LR9 1 ; INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.two}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; BLT.S LR9 LR14 {{label}}_pair ;;
    {% endif %}
    {% if n % 2 %}
    SET LR4 CR0 ;; DEC LR4 1 ;;
    {{gather(label ~ '_odd')}}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail_ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    {% endif %}
    INC LR6 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ; DEC LR2 1 ;;
    {% if in0_d1 > 2 %}INC LR13 {{in0_d1 - 2}} ;;{% endif %}
packed_outer:
    SET LR6 LR8 ;;
    {% if in0_d2 // 128 %}
    SET LR12 CR0 ;;
packed_full:
    {{packed_chunk(128, 'packed_full_chunk')}}
    INC LR12 1 ; BLT.S LR12 {{cr.chunks_last}} packed_full ;;
    {% endif %}
    {% if in0_d2 % 128 %}
    {{packed_chunk(in0_d2 % 128, 'packed_tail_chunk')}}
    {% endif %}
    ADD LR8 LR8 {{cr.plane_pitch}} ; INC LR11 1 ; BLT.S LR11 {{cr.outer_last}} packed_outer ;;
    HALT ;;
{% else %}
{# Transpose the lane axis: one input scalar from each feature row per output lane. #}
{% macro group(n, label, ds) %}
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
    {% if n > 2 %}INC LR13 {{n - 2}} ;;{% endif %}
    DEC LR4 1 ;;
    {% if n > 1 %}
{{label}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; INC LR5 1 ; ADD LR1 LR1 {{cr.input_pitch}} ; LD.MULT R0 LR1 {{cr.in0}} ; BLT.S LR5 LR13 {{label}} ;;
    {% endif %}
    MULT.EE LR3 CR1 0 LR0 {{cr.full_ds}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR4 1 ; ADD LR1 LR1 {{cr.input_pitch}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endmacro %}
{% macro chunk(n, label) %}
    SET LR3 CR0 ; SET LR9 CR0 ; SET LR14 CR0 ;;
    {% if n > 1 %}INC LR14 {{n - 1}} ;;{% endif %}
{{label}}_lane:
    SET LR1 LR6 ;;
    {% if in0_d1 // 128 %}
    SET LR10 CR0 ;;
{{label}}_group:
    {{group(128, label ~ '_full', cr.full_ds)}}
    INC LR10 1 ; BLT.S LR10 {{cr.group_last}} {{label}}_group ;;
    {% endif %}
    {% if in0_d1 % 128 %}
    {{group(in0_d1 % 128, label ~ '_tail', cr.tail_ds)}}
    {% endif %}
    INC LR3 1 ; INC LR9 1 ; BLT.S LR9 LR14 {{label}}_lane ;;
    INC LR6 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR8 CR0 ;;
    DEC LR2 1 ; SET LR11 CR0 ;;
outer:
    SET LR6 LR8 ;;
    {% if in0_d2 // 128 %}
    SET LR12 CR0 ;;
full_chunk:
    {{chunk(128, 'full')}}
    INC LR12 1 ; BLT.S LR12 {{cr.chunks_last}} full_chunk ;;
    {% endif %}
    {% if in0_d2 % 128 %}
    {{chunk(in0_d2 % 128, 'tail')}}
    {% endif %}
    ADD LR8 LR8 {{cr.plane_pitch}} ; INC LR11 1 ; BLT.S LR11 {{cr.outer_last}} outer ;;
    HALT ;;
{% endif %}
