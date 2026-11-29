{% set cb = (cin + 127) // 128 %}
{% macro addi(reg, value) %}
{% for i in range(value // 255) %}    INC {{reg}} 255 ;;{% endfor %}
{% if value % 255 %}    INC {{reg}} {{value % 255}} ;;{% endif %}
{% endmacro %}
{% macro subi(reg, value) %}
{% for i in range(value // 255) %}    DEC {{reg}} 255 ;;{% endfor %}
{% if value % 255 %}    DEC {{reg}} {{value % 255}} ;;{% endif %}
{% endmacro %}
{% macro tap(y, x, tag) %}
    SET LR14 LR7 ; SET LR8 LR3 ;;
    INC LR14 {{y}} ; INC LR8 {{x}} ;;
    BLT.S LR14 CR0 skip_{{tag}}_{{y}}_{{x}} ;;
    BGE.S LR14 {{cr.in0_d2}} skip_{{tag}}_{{y}}_{{x}} ;;
    BLT.S LR8 CR0 skip_{{tag}}_{{y}}_{{x}} ;;
    BGE.S LR8 {{cr.in0_d3}} skip_{{tag}}_{{y}}_{{x}} ; ADD LR10 LR9 LR12 ;;
    {{ addi('LR10', (y * in0_d3 + x) * cb) }}
{% for c in range(cb) %}
    LD.MULT R0 LR10 {{cr.in0}} ;;
    LD.MULT.CYCLIC LR6 {{cr.weights}} LR15 ;;
    MULT.RC.VV LR15 R0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L ; INC LR6 1 ; LD.MULT.CYCLIC LR6 {{cr.weights}} LR15 ;;
    MULT.RC.VV LR15 R0 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.full}}.L ; INC LR6 1 ; INC LR10 1 {% if loop.last %}; B end_{{tag}}_{{y}}_{{x}} {% endif %};;
{% endfor %}
skip_{{tag}}_{{y}}_{{x}}:
    INC LR6 {{2 * cb}} ;;
end_{{tag}}_{{y}}_{{x}}:
{% endmacro %}
    SET LR15 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR11 CR0 ;;
    INC LR11 128 ;;
channel:
    SET LR3 CR0 ; SET LR12 CR0 ;;
{% if padding %}    DEC LR3 {{padding}} ; DEC LR12 {{padding * cb}} ;;{% endif %}
column_group:
    SET LR4 CR0 ; SET LR0 CR0 ;;
    INC LR0 4 ;;
column:
    SET LR7 CR0 ; SET LR9 CR0 ;;
{% if padding %}    DEC LR7 {{padding}} ;; {{ subi('LR9', padding * in0_d3 * cb) }}{% endif %}
height_loop:
    SET LR6 LR5 ;;
    LD.MULT R0 LR6 {{cr.weights}} ;;
    MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ; INC LR6 1 ; LD.MULT R0 LR6 {{cr.weights}} ;;
    MULT.VE LR15 CR1 0 LR15 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR4 {{cr.one}}.L ; INC LR6 1 ;;
{% for y in range(kh) %}{% for x in range(kw) %}{{tap(y,x,0)}}{% endfor %}{% endfor %}
    INC LR4 1 ; INC LR7 {{stride}} ;;
    {{ addi('LR9', stride * in0_d3 * cb) }}
    BLT.S LR7 {{cr.yend}} height_loop ;;
    DEC LR0 1 ;;
    BGE.S LR4 LR11 store ;;
    BLT.S CR0 LR0 no_store ;;
store:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.outds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR1 ;;
    INC LR1 1 ; SET LR4 CR0 ;;
no_store:
    INC LR3 {{stride}} ; INC LR12 {{stride * cb}} ;;
    BLT.S CR0 LR0 column ;;
    BLT.S LR3 {{cr.xend}} column_group ;;
    {{ addi('LR5', 2 * (1 + kh * kw * cb)) }}
    INC LR2 1 ;;
    BLT.S LR2 {{cr.out0_d1}} channel ;;
    HALT ;;
