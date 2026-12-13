{% set full = cr.ds_pair ~ '.H' %}
{% set tail = cr.ds_pair ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(coefficient, acc) %}
    MULT.VE LR14 {{ coefficient }} 0 LR14 {{ full }} {{ qi }} ; ACC.{{ acc }} ;;
{% endmacro %}
    SET LR14 CR0 ;;
{% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_exp2 }} LR14 ;;
    INC LR14 1 ;;
{% endfor %}
    SET LR14 CR0 ; SET LR2 CR0 ;;
    {{ product('CR0', 'ADD.FIRST') }}
    ACTIVATE.QUANTIZE exp2 {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT R0 LR14 {{ cr.scalar }} ;;
    {{ product(cr.fp_hi, 'ADD.FIRST') }}
    {{ product(cr.fp_lo, 'SUB') }}
    {{ product(cr.nx_scale, 'ADD') }}
    ACTIVATE.QUANTIZE identity {{ full }} {{ qi }} {{ cr.scalar }} LR14 ;;
    LD.MULT.CYCLIC LR14 {{ cr.scalar }} LR14 ;;
{% if in0_d2 == 1 and in0_d3 % 128 == 0 %}
    SET LR1 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    SET LR7 CR0 ; DEC LR3 1 ;;
    INC LR7 32 ;;
one_batch:
    SET LR4 CR0 ;;
one_chunk:
    LD.MULT R0 LR1 {{ cr.in0 }} ; SET LR12 CR0 ; SET LR13 CR0 ; SET LR6 CR0 ;;
one_group:
    SET LR10 CR0 ; SET LR11 CR0 ;;
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD10 7 ;;
{% for i in range(3) %}
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.RESHAPE LRD12 LRD10 7 ; ADDBI LRD12 1 ; ADDBI LRD10 1 ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; ADDBI LRD12 1 ; INC LR6 1 ;;
    BLT.S LR6 LR7 one_group ;;
    INC LR1 1 ; INC LR4 1 ;;
    BLT.S LR4 {{ cr.batch_stride }} one_chunk ;;
    INC LR5 1 ;;
    BLT.S LR5 LR0 one_batch ;;
    HALT ;;
{% else %}
{% macro packed_group(slots, tag) %}
    SET LR11 CR0 ;;
    DEC LR11 1 ;;
{% for slot in range(slots) %}
{% if in0_d2 == 32 and slots == 4 %}
    SET LR4 LR7 ; SET LR5 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
{{tag}}_fast_{{slot}}:
    MULT.EE LR10 CR1 0 LR14 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR11 {{ cr.one }}.L ; ADD LR4 LR4 LR1 ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR11 1 ; INC LR5 1 ; BLT.S LR5 LR9 {{tag}}_fast_{{slot}} ;;
    MULT.EE LR10 CR1 0 LR14 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR11 {{ cr.one }}.L ; INC LR11 1 ;;
    INC LR10 1 ;;
{% else %}
    SET LR4 LR7 ; SET LR5 CR0 ;;
{{tag}}_height_{{slot}}:
    LD.MULT R0 LR4 {{ cr.in0 }} ;;
    MULT.EE LR10 CR1 0 LR14 {{ full }} {{ qi }} ; AGG.SUM.FIRST LR11 {{ cr.one }}.L ; INC LR11 1 ; ADD LR4 LR4 LR1 ; INC LR5 1 ;;
    BLT.S LR11 LR12 {{tag}}_not_full_{{slot}} ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ; SET LR11 CR0 ;;
    DEC LR11 1 ;;
{{tag}}_not_full_{{slot}}:
    BLT.S LR5 LR9 {{tag}}_height_{{slot}} ;;
    INC LR10 1 ;;
    BLT.S LR10 LR13 {{tag}}_lane_ok_{{slot}} ;;
    SET LR10 CR0 ; INC LR7 1 ;;
{{tag}}_lane_ok_{{slot}}:
{% endif %}
{% endfor %}
{% if in0_d2 == 32 and slots == 4 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
    BLT.S LR10 LR13 {{tag}}_fast_lane_ok ;;
    SET LR10 CR0 ; INC LR7 1 ;;
{{tag}}_fast_lane_ok:
{% endif %}
{% if (slots * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} LR8.{% if slots == 4 %}L{% else %}H{% endif %} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% endif %}
{% endmacro %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR6 CR0 ;;
    DEC LR3 1 ; SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR12 127 ; INC LR13 128 ;;
{% if in0_d2 == 32 %}
    DEC LR9 2 ;;
{% endif %}
packed_plane:
    SET LR7 LR2 ; SET LR10 CR0 ; SET LR0 CR0 ;;
{% if in0_d3 // 4 %}
packed_groups:
    {{ packed_group(4, 'full_group') }}
    INC LR0 1 ; BLT.S LR0 LR15 packed_groups ;;
{% endif %}
{% if in0_d3 % 4 %}
{% if in0_d2 == 32 %}
    INC LR9 2 ;;
{% endif %}
    {{ packed_group(in0_d3 % 4, 'last_group') }}
{% if in0_d2 == 32 %}
    DEC LR9 2 ;;
{% endif %}
{% endif %}
    ADD LR2 LR2 {{ cr.channel_stride }} ; INC LR6 1 ; BLT.S LR6 {{ cr.planes }} packed_plane ;;
    HALT ;;
{% if false %}
    SET LR3 CR0 ; SET LR7 CR0 ; SET LR2 CR0 ;;
    DEC LR3 1 ;;
channel:
    SET LR6 LR7 ; SET LR8 CR0 ;;
batch:
{% if out0_d3 % 128 == 0 %}
    SET LR4 LR6 ; SET LR1 CR0 ; LD.MULT R0 LR6 {{ cr.in0 }} ;;
    BEQ {{ cr.channel_stride }} CR1 stream_last ;;
stream:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; INC LR3 1 ; INC LR1 1 ; BLT.S LR1 LR9 stream ;;
stream_last:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR3 1 ;;
{% else %}
    SET LR4 LR6 ; SET LR1 CR0 ;;
height:
    SET LR5 CR1 ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
chunk:
    MULT.RC.VV LR14 R0 0 LR14 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; BEQ LR5 {{ cr.dimensions }}.H last_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ; INC LR3 1 ; INC LR5 1 ; B chunk ;;
last_chunk:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ tail }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR4 1 ; INC LR3 1 ; INC LR1 1 ;;
    BLT.S LR1 {{ cr.dimensions }}.L height ;;
{% endif %}
    ADD LR6 LR6 {{ cr.batch_stride }} ; INC LR8 1 ;;
    BLT.S LR8 LR0 batch ;;
    ADD LR7 LR7 {{ cr.channel_stride }} ; INC LR2 1 ;;
    BLT.S LR2 {{ cr.channels }} channel ;;
    HALT ;;
{% endif %}
{% endif %}
