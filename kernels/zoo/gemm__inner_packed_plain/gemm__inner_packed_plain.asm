{% macro mac(prefetch, branch='') %}
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; INC LR3 1{% if prefetch %} ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; ADD LR2 LR2 {{cr.tiles}}{% endif %}{{branch}} ;;
{% endmacro %}
{% macro chunk(count, label, repeat=false) %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ; SET LR3 CR0 ;;
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; ADD LR2 LR2 {{cr.tiles}} ; SET LR7 CR0 ; DEC LR3 1 ;;
{% if count > 1 %}
    {% if count == 2 %}DEC LR7 1{% else %}INC LR7 {{count - 3}}{% endif %} ;;
{{label}}_tap:
    {{mac(true, ' ; BLT.S LR3 LR7 ' ~ label ~ '_tap')}}
{% endif %}
    {{mac(false, ' ; DEC LR8 1 ; BNE LR8 CR1 ' ~ label if repeat else '')}}
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ;;
    INC LR5 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    SET LR12 {{cr.in0_d0}} ;;
batch:
    SET LR6 CR0 ; SET LR10 {{cr.s0_n}} ;;
    DEC LR6 1 ;;
channel:
    SET LR9 {{cr.tiles}} ; SET LR1 LR11 ;;
tile:
    LD.MULT R0 LR5 {{cr.in1}} ; SET LR4 LR6 ; SUB LR2 LR1 {{cr.tiles}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; SET LR8 {{cr.chunks}} ;;
{% if s0_k >= 128 %}
full_chunk:
    {{chunk(128, 'full_chunk', s0_k >= 256)}}
{% endif %}
{% if s0_k % 128 %}
    {{chunk(s0_k % 128, 'tail_chunk')}}
{% endif %}
    DEC LR9 1 ; BEQ LR9 CR1 last_tile ;;
    {{store(cr.full)}}
    INC LR1 1 ; B tile ;;
last_tile:
    {{store(cr.tail)}}
    SET LR6 LR4 ; DEC LR10 1 ; BNE LR10 CR1 channel ;;
    ADD LR11 LR11 {{cr.batch_stride}} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
