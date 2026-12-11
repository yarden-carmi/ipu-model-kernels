{% macro product(slot, ra) %}
    MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L
{%- endmacro %}
{% macro load_input(ra) %}LD.MULT {{ ra }} LR3 {{ cr.in0 }} ; INC LR3 1 ; DEC LR8 1{%- endmacro %}
{% macro load_weight(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{%- endmacro %}
{% macro store(ds) %}ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;{% endmacro %}
{% macro finish() %}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    ADD LR10 LR10 {{ cr.wstep }} ; DEC LR11 1 ; INC LR14 2 ;;
    BNE LR11 CR0 feature ;;
    SET LR5 LR12 ; DEC LR9 1 ;;
    BNE LR9 CR0 batch ;;
    HALT ;;
{% endmacro %}
{% if out0_d1 > 1 %}
{# Keep both weight planes resident while reducing a K chunk into all live
   output lanes. Traverse chunks in the original accumulation order. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR9 {{ cr.out0_d0 }} ;;
    SET LR15 CR0 ; INC LR15 128 ; DEC LR7 1 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 CR0 ;;
    DEC LR10 1 ;;
feature:
    SET LR12 LR5 ; SET LR13 {{ cr.out0_d1 }} ;;
tile:
{% if bias %}
    SET LR6 LR14 ; LD.MULT R1 LR14 {{ cr.b }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.b }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
    SET LR6 LR12 ; SET LR4 LR10 ; SET LR8 {{ cr.chunks }} ;;
    SET LR2 LR13 ; BLT.S LR13 LR15 bound ;;
    SET LR2 LR15 ;;
bound:
    DEC LR2 2 ;;
    SET LR3 LR2 ;;
chunk:
    SET LR12 LR6 ; {{ load_weight('LR0') }} ;;
    {{ load_weight('LR1') }} ; SET LR2 CR0 ;;
    LD.MULT R0 LR12 {{ cr.in0 }} ; DEC LR2 1 ; BLT.S LR3 CR0 final_pair ;;
position:
    {{ product('LR0', 'R0') }} ; INC LR2 1 ;;
    {{ product('LR1', 'R0') }} ; LD.MULT R0 LR12 {{ cr.in0 }} ; ADD LR12 LR12 {{ cr.chunks }} ; BLT.S LR2 LR3 position ;;
final_pair:
    {{ product('LR0', 'R0') }} ; INC LR2 1 ;;
    {{ product('LR1', 'R0') }} ; INC LR6 1 ; DEC LR8 1 ; BLT.S CR1 LR8 chunk ;;
    SUB LR13 LR13 LR2 ; INC LR12 1 ;;
    DEC LR13 1 ;;
    BEQ LR13 CR0 last_tile ;;
    {{ store(cr.full) }}
    {{ finish() }}
{% elif (in0_d2 + 127) // 128 <= 32 %}
{# A one-lane launch has no position or output-tile loop. Fold its
   bookkeeping into the bias, prefetch and store words. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR9 {{ cr.out0_d0 }} ;;
    DEC LR7 1 ; DEC LR5 1 ; SET LR2 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 CR0 ;;
    DEC LR10 1 ;;
feature:
{% if bias %}
    LD.MULT R1 LR14 {{ cr.b }} ; SET LR4 LR10 ; SET LR3 LR5 ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR14 1 ; LD.MULT R0 LR14 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; INC LR14 1 ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% else %}
    SET LR4 LR10 ; SET LR3 LR5 ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{% endif %}
{% for j in range((in0_d2 + 127) // 128) %}
    {{ load_weight('LR0') }} ;;
    {{ product('LR0', 'R0') }} ; {{ load_weight('LR1') }} ;;
    {{ product('LR1', 'R0') }}{% if not loop.last %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1{% else %} ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; ADD LR10 LR10 {{ cr.wstep }} ; DEC LR11 1 ; BNE LR11 CR1 feature{% endif %} ;;
{% endfor %}
    SET LR5 LR3 ; DEC LR9 1 ;;
    BNE LR9 CR0 batch ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ; SET LR9 {{ cr.out0_d0 }} ;;
    DEC LR7 1 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 CR0 ;;
    DEC LR10 1 ;;
feature:
    SET LR12 LR5 ; SET LR13 {{ cr.out0_d1 }} ;;
tile:
{% if bias %}
    SET LR6 LR14 ; SET LR2 CR0 ; LD.MULT R1 LR14 {{ cr.b }} ;;
    MULT.VE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.b }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 CR0 ;;
{% endif %}
position:
    SUB LR3 LR12 CR1 ; SET LR4 LR10 ; SET LR8 {{ cr.chunks }} ;;
{% if (in0_d2 + 127) // 128 <= 32 %}
    {{ load_input('R0') }} ;;
{% for j in range((in0_d2 + 127) // 128) %}
    {{ load_weight('LR0') }} ;;
    {{ product('LR0', 'R0') }} ; {{ load_weight('LR1') }} ;;
    {{ product('LR1', 'R0') }}{% if not loop.last %} ; {{ load_input('R0') }}{% endif %} ;;
{% endfor %}
{% else %}
    {{ load_input('R0') }} ;;
{% for i in range(2) %}
chunk{{ i }}:
    {{ load_weight('LR0') }} ;;
    {{ product('LR0', 'R' ~ i) }} ; {{ load_weight('LR1') }} ; BEQ LR8 CR0 last_chunk{{ i }} ;;
    {{ product('LR1', 'R' ~ i) }} ; {{ load_input('R' ~ (1-i)) }}{% if i %} ; B chunk0{% endif %} ;;
{% endfor %}
{% for i in range(2) %}
last_chunk{{ i }}:
    {{ product('LR1', 'R' ~ i) }}{% if not i %} ; B finish_position{% endif %} ;;
{% endfor %}
{% endif %}
finish_position:
    ADD LR12 LR12 {{ cr.chunks }} ; DEC LR13 1 ; INC LR2 1 ;;
    BEQ LR13 CR0 last_tile ;;
    BLT.S LR2 LR1 position ;;
    {{ store(cr.full) }}
    {{ finish() }}
{% endif %}
