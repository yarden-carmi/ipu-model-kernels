{# Stream the packed K-major input and broadcast each scalar over output lanes. #}
{% macro step(distance, label) %}
{% if distance // 128 %}
    INC LR2 {{ distance // 128 }} ;;
{% endif %}
{% if distance % 128 %}
    INC LR3 {{ distance % 128 }} ;;
    BLT.S LR3 {{ cr.width }} {{ label }} ;;
    INC LR2 1 ; SUB LR3 LR3 {{ cr.width }} ;;
{{ label }}:
{% endif %}
{% endmacro %}
{% macro product() %}
    LD.MULT R0 LR2 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; DEC LR9 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ;;
    SET LR11 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
{% if in0_d0 == 1 and in0_d1 < k and 2 * in0_d1 <= 128 and in0_d1 % 2 == 1 and k % 2 == 0 %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR13 LR11 ;;
    SET LR15 LR11 ; SET LR8 CR0 ; SET LR14 CR0 ;;
    INC LR14 2 ;;
view_init:
    BLT.S LR15 LR14 view_init_done ;;
    DEC LR15 2 ; INC LR2 1 ; B view_init ;;
view_init_done:
    BEQ LR15 CR0 view_init_even ;;
    INC LR3 {{ in0_d1 }} ; INC LR8 1 ;;
view_init_even:
    SET LR9 {{ cr.k }} ;;
{% else %}
    SET LR2 LR8 ; SET LR3 LR11 ; SET LR9 {{ cr.k }} ;;
{% endif %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
scalar:
    {{ product() }}
    BEQ LR9 CR0 end_scalar ;;
{% if in0_d0 == 1 and in0_d1 < k and 2 * in0_d1 <= 128 and in0_d1 % 2 == 1 and k % 2 == 0 %}
    INC LR2 {{ in0_d1 // 2 }} ; INC LR13 {{ in0_d1 }} ;;
    BEQ LR8 CR0 view_even ;;
    DEC LR3 {{ in0_d1 }} ; INC LR2 1 ; SET LR8 CR0 ; B view_wrap ;;
view_even:
    INC LR3 {{ in0_d1 }} ; INC LR8 1 ;;
view_wrap:
    BLT.S LR13 {{ cr.k }} scalar ;;
    SUB LR13 LR13 {{ cr.k }} ; INC LR3 1 ;;
    SUB LR2 LR2 {{ cr.half_k }} ; B scalar ;;
{% else %}
    {{ step(in0_d1, 'even_carry_done') }}
    {{ product() }}
    BEQ LR9 CR0 end_scalar ;;
    {{ step(((2 * in0_d1 + 127) // 128) * 128 - in0_d1, 'odd_carry_done') }}
    B scalar ;;
{% endif %}
end_scalar:
    DEC LR6 1 ;;
    BEQ LR6 CR0 last_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    INC LR11 1 ; BLT.S LR11 {{ cr.width }} next_row ;;
    INC LR8 1 ; SET LR11 CR0 ;;
next_row:
    DEC LR10 1 ;;
    BNE LR10 CR0 row ;;
    HALT ;;
