{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% macro add_first() %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.qf_addends }}.L ; ACC.ADD.FIRST
{% endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12
{% endmacro %}
{% macro emit(tag, target) %}
{% if out0_d2 % 128 and out0_d2 > 128 %}
    SET LR12 LR1 ; BEQ LR9 CR1 tail_{{ tag }} ;;
    {{ store(cr.full) }} ; B stored_{{ tag }} ;;
tail_{{ tag }}:
    {{ store(cr.tail) }} ;;
stored_{{ tag }}:
    INC LR1 1 ; DEC LR9 1 ; BNE LR9 CR1 {{ target }} ;;
{% else %}
    SET LR12 LR1 ; {{ store(cr.tail if out0_d2 % 128 else cr.full) }} ; INC LR1 1 ; DEC LR9 1 ; BNE LR9 CR1 {{ target }} ;;
{% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR3 CR0 ;;
    SET LR11 {{ cr.spatial }}.H ; SET LR9 {{ cr.limits }}.L ;;
class_row:
    LD.MULT R0 LR1 {{ cr.addends }} ;;
    {{ add_first() }} ;;
    {{ emit('class', 'class_row') }}
patch_y:
    SET LR4 LR3 ; SET LR5 CR0 ; SET LR10 {{ cr.spatial }}.L ;;
patch_x:
    SET LR2 CR0 ; SET LR9 {{ cr.limits }}.L ;;
block:
    LD.MULT R0 LR1 {{ cr.addends }} ; SET LR6 LR4 ; SET LR8 {{ cr.limits }}.H ;;
    {{ add_first() }} ; LD.MULT.CYCLIC LR2 {{ cr.weights }} LR0 ;;
tap_row:
    SET LR13 LR6 ; LD.MULT R0 LR13 {{ cr.in0 }} ; SET LR7 LR5 ; ADD LR6 LR6 {{ cr.chunks }} ;;
{% for kx in range(s0_kw) %}
    MULT.RC.VE LR0 LR7 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.weights }} LR0
    {%- if not loop.first %} ; INC LR7 1{% endif %}{% if loop.last %} ; DEC LR8 1 ; BNE LR8 CR1 tap_row{% endif %} ;;
{% endfor %}
    {{ emit('patch', 'block') }}
    DEC LR10 1 ; INC LR5 {{ s0_stride }} ; BEQ LR10 CR1 next_y ;;
    BNE LR5 {{ cr.lanes }} patch_x ;;
    SET LR5 CR0 ; INC LR4 1 ; B patch_x ;;
next_y:
    ADD LR3 LR3 {{ cr.y_step }} ; DEC LR11 1 ; BNE LR11 CR1 patch_y ;;
    HALT ;;
