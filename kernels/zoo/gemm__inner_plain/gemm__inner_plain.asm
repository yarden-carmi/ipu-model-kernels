{% set chunks = (s0_k + 127) // 128 %}
{% set tail = (s0_n - 1) % 128 + 1 %}
{% set f = cr.full ~ '.L' %}
{% set slots = ['LR0', 'LR9', 'LR10', 'LR11'] %}
{% macro dot(i, ds, next=true, branch='') %}
    MULT.RC.VV {{slots[i]}} R0 0 LR0 {{ds}} {{cr.qf_in0}}.L ; AGG.SUM LR3 {{ds}}{% if i == 0 %} ; INC LR3 1{% endif %}{% if next %} ; LD.MULT R0 LR6 {{cr.w}} ; INC LR6 1{% endif %}{{branch}} ;;
{% endmacro %}
{% macro tile(count, ds, name) %}
    {# The residual's view stride is the logical M, not a stored axis.
       Gather directly into the live accumulator; never stage a transpose. #}
    SET LR11 LR6 ; SET LR6 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR7 CR0 ;;
{% if count > 1 %}    INC LR4 {{count-1}} ;;{% endif %}
    DEC LR3 1 ;;
{{name}}_gather:
    LD.MULT R0 LR5 {{cr.in1}} ;;
    MULT.EE LR2 CR1 0 LR0 {{f}} {{cr.qf_in1}}.L ; ACC.RESHAPE LRD0 LRD6 7 ; INC LR3 1 ;;
    ADDBI LRD6 1{% if in1_d1 // 128 %} ; INC LR5 {{in1_d1 // 128}}{% endif %}{% if in1_d1 % 128 %} ; INC LR2 {{in1_d1 % 128}}{% endif %} ;;
{% if in1_d1 % 128 %}
    BLT.S LR2 LR9 {{name}}_gather_next ;;
    SUB LR2 LR2 LR9 ; INC LR5 1 ;;
{{name}}_gather_next:
{% endif %}
    BLT.S LR3 LR4 {{name}}_gather ;;
    SET LR6 LR11 ; ADD LR11 LR10 LR9 ;;
    SET LR7 {{cr.blocks}} ;;
    SUB LR7 LR7 LR14 ;;
{% if tail < 128 %}    DEC LR7 1 ;;{% endif %}
    LD.MULT R1 LR7 {{cr.bias}} ;;
    MULT.VE LR9 CR1 0 LR0 {{ds}} {{cr.qf_in0}}.L ; ACC.ADD ; SET LR7 LR12 ;;
    SET LR4 CR0 ;;
{% if count > 2 %}    INC LR4 {{count-2}} ;;{% endif %}
{% for g in range((chunks + 3) // 4) %}
{# Keep this group resident while streaming weights for all live channels. #}
{% set size = [4, chunks - 4*g] | min %}
{% if size == 1 and count > 1 %}    DEC LR4 1 ;;{% endif %}
    SET LR3 CR0 ; LD.MULT R0 LR6 {{cr.w}} ; INC LR6 1 ;;
    DEC LR3 1 ;;
{% for i in range(size) %}
    LD.MULT.CYCLIC LR7 {{cr.in0}} {{slots[i]}} ; INC LR7 1 ;;
{% endfor %}
{% if count > 1 %}
{{name}}_{{g}}:
{% for i in range(size) %}
    {{dot(i, cr.ktail ~ '.L' if 4*g+i == chunks-1 else f, true, ' ; BLT.S LR3 LR4 ' ~ name ~ '_' ~ g if i == size-1 else '')}}
{% endfor %}
{% endif %}
{% for i in range(size) %}
    {{dot(i, cr.ktail ~ '.L' if 4*g+i == chunks-1 else f, i < size-1)}}
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR12 CR0 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR15 CR0 ;;
    INC LR9 128 ;;
    ADD LR10 LR9 LR9 ;;
    ADD LR11 LR10 LR9 ;;
    DEC LR1 1 ; DEC LR12 1 ;;
row:
    SET LR6 CR0 ; SET LR2 LR15 ; SET LR14 {{cr.blocks}} ;;
    SET LR5 LR8 ;;
res_start:
    BLT.S LR2 LR9 res_ready ;;
    SUB LR2 LR2 LR9 ; INC LR5 1 ; B res_start ;;
res_ready:
    DEC LR6 1 ;;
{% if tail < 128 %}
    DEC LR14 1 ;;
{% endif %}
{% if s0_n >= 128 %}
{% if tail < 128 %}BEQ LR14 CR0 tail_tile ;;{% endif %}
full_tile:
    {{tile(128, f, 'full')}}
    DEC LR14 1 ; BNE LR14 CR1 full_tile ;;
{% endif %}
{% if tail < 128 %}
tail_tile:
    {{tile(tail, cr.tail ~ '.L', 'tail')}}
{% endif %}
    SET LR12 LR7 ; DEC LR13 1 ; INC LR15 1 ; BEQ LR13 CR1 done ;;
    BNE LR15 {{cr.in1_d1}} row ;;
    ADD LR8 LR8 {{cr.batch_rows}} ; SET LR15 CR0 ; B row ;;
done:
    HALT ;;
