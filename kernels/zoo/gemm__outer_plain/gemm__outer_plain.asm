{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set q = cr.qf_affine ~ '.L' %}
{% set blocks = s0_n // 128 %}
{% set tiles = (s0_m + 127) // 128 %}
{% macro vec(op='ADD', fmt=q, src='CR1') %}
    MULT.VE LR0 {{ src }} 0 LR0 {{ f }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro store(base, ptr, activation='identity', fmt=q) %}
    ACTIVATE.QUANTIZE {{ activation }} {{ f }} {{ fmt }} {{ base }} {{ ptr }}
{%- endmacro %}
{% macro pair(base, ptr) %}
    {{ store(base, ptr) }} ;;
    LD.MULT R0 {{ ptr }} {{ base }} ;;
    {{ vec('SUB') }} ; {{ store(base, ptr) }} ; INC {{ ptr }} 1 ;;
    INC {{ ptr }} 1 ;;
{% endmacro %}
{% macro addpair(base, ptr) %}
    LD.MULT R0 {{ ptr }} {{ base }} ;;
    {{ vec() }} ; LD.MULT R0 {{ ptr }} {{ base }} ; INC {{ ptr }} 1 ;;
    {{ vec() }} ; INC {{ ptr }} 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    SET LR12 CR0 ; SET LR11 CR0 ; SET LR13 CR0 ;;
    INC LR12 125 ; INC LR13 2 ;;
gemm_tile:
    SET LR7 CR0 ; SET LR10 CR0 ;;
    DEC LR7 1 ;;
gemm_channel:
    {{ vec('ADD.FIRST', src='CR0') }} ; SET LR5 LR8 ;;
    BEQ LR15 CR0 dot_setup ;;
    BEQ LR15 LR13 dot_setup ;;
    SET LR4 LR9 ;;
    {{ addpair(cr.partial, 'LR4') }}
dot_setup:
    SET LR6 CR0 ; DEC LR5 {{ tiles }} ;;
dot_block:
    LD.MULT R0 LR7 {{ cr.w }} ; INC LR7 1 ; SET LR1 CR0 ;;
    LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 {{ tiles }} ; INC LR6 {{ tiles }} ; DEC LR1 1 ;;
dot_k:
    MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR1 1 ; LD.MULT.CYCLIC LR5 {{ cr.in0 }} LR0 ; INC LR5 {{ tiles }} ; BLT.S LR1 LR12 dot_k ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; INC LR1 1 ;;
    {% for i in range((127 * tiles + 254) // 255) %}
    INC LR6 {{ [255, 127 * tiles - i * 255] | min }} ;;
    {% endfor %}
    BLT.S LR6 {{ cr.k_end }} dot_block ;;
    {{ pair(cr.partial, 'LR9') }}
    INC LR10 1 ;;
    {% for i in range((s0_n + 254) // 255) %}
    {% if loop.first %} SET LR4 CR0 ;;{% endif %} INC LR4 {{ [255, s0_n - i * 255] | min }} ;;
    {% endfor %}
    BLT.S LR10 LR4 gemm_channel ;;
    INC LR8 1 ; SET LR4 CR0 ;;
    INC LR4 {{ tiles }} ;;
    BLT.S LR8 LR4 gemm_tile ;;
    BGE.S LR15 LR13 finish ;;
    SET LR1 CR0 ;;
{% for i in range(5) %}
    {% if i %}INC LR14 1 ;{% endif %} LD.LUT {{ i }} CR0 LR14 ;;
{% endfor %}
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR11 CR0 ;;
    SET LR4 CR0 ; SET LR5 CR0 ; SET LR14 CR0 ;;

{# Gather one component from the channel-major partial sums into channel lanes. #}
{% macro gather(label) %}
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR12 CR0 ;;
    INC LR12 126 ; LD.MULT R0 LR6 {{ cr.partial }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.RESHAPE LRD4 LRD2 7 ; INC LR6 2 ; LD.MULT R0 LR6 {{ cr.partial }} ;;
{{ label }}:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.RESHAPE LRD4 LRD2 7 ; INC LR6 2 ; LD.MULT R0 LR6 {{ cr.partial }} ; ADDBI LRD2 1 ; DEC LR12 1 ; BNE LR12 CR1 {{ label }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.RESHAPE LRD4 LRD2 7 ; ADDBI LRD2 1 ;;
{% endmacro %}

token:
    SET LR7 LR14 ; SET LR10 LR11 ; SET LR13 CR0 ;;
    SET LR15 CR0 ;;
residual_block:
    SET LR6 LR7 ; SET LR1 CR0 ;;
    INC LR1 {{ 2 * blocks + 2 }} ;;
    {{ gather('gather_hi') }}
    {{ pair(cr.tmp, 'LR1') }}
    ADD LR6 LR7 CR1 ;;
    {{ gather('gather_lo') }}
    DEC LR1 2 ;;
    {{ addpair(cr.tmp, 'LR1') }}
    {{ addpair(cr.affine, 'LR15') }}
    LD.MULT R0 LR10 {{ cr.in1 }} ;;
    {{ vec(fmt=qr) }} ; INC LR10 1 ;;
    {{ pair(cr.tmp, 'LR13') }}
    {% if blocks > 1 %}
    INC LR7 255 ; SET LR1 CR0 ;;
    INC LR7 1 ;;
    INC LR1 {{ 2 * blocks }} ;;
    BLT.S LR13 LR1 residual_block ;;
    {% endif %}

{# Reduce either residual sums or the squares of centered values. #}
{% macro reduce(square=false) %}
    {{ vec('ADD.FIRST', src='CR0') }} ; SET LR6 CR0 ;;
    {% for i in range(blocks) %}
    {% if square %}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR6 1 ;;
    {% else %}
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; LD.MULT R0 LR6 {{ cr.tmp }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; INC LR6 1 ;;
    {% endif %}
    {% endfor %}
    SET LR1 CR0 ; SET LR7 CR0 ;;
    INC LR1 {{ 2 * blocks }} ; INC LR7 {{ 6 * blocks }} ;;
    {{ pair(cr.tmp, 'LR1') }}
    DEC LR1 2 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR7 {{ cr.affine }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ cr.affine }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; DEC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
{% endmacro %}
    {{ reduce() }}
    {{ pair(cr.tmp, 'LR1') }}
    SET LR13 CR0 ; SET LR6 CR0 ;;
    {% for i in range(blocks) %}
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    {{ vec('ADD.FIRST') }} ; LD.MULT R0 LR6 {{ cr.tmp }} ; INC LR6 1 ;;
    {{ vec() }} ; SET LR1 CR0 ; INC LR6 1 ;;
    INC LR1 {{ 2 * blocks }} ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ vec('SUB') }} ; INC LR1 1 ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ vec('SUB') }} ;;
    {{ pair(cr.tmp, 'LR13') }}
    {% endfor %}
    {{ reduce(true) }}
    INC LR7 1 ; LD.MULT R0 LR7 {{ cr.affine }} ;;
    {{ vec() }} ; {{ store(cr.tmp, 'LR1', 'rsqrt') }} ;;
    {# Refine the rounded rsqrt seed: r += r * (1 - v*r*r) / 2. #}
    SET LR3 LR1 ;;
    INC LR3 4 ;;
    {{ store(cr.tmp, 'LR3') }} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR3 1 ; {{ store(cr.tmp, 'LR3') }} ;;
    LD.MULT R0 LR3 {{ cr.tmp }} ;;
    {# Reload the saved variance and multiply by seed squared. #}
    DEC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.SUB.FIRST ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.affine }} ;;
    {{ vec() }} ;;
    {{ vec() }} ; {{ store(cr.tmp, 'LR3') }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; {{ store(cr.tmp, 'LR3') }} ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR0 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; {{ store(cr.tmp, 'LR3') }} ;;
    SET LR2 CR0 ; SET LR6 CR0 ; SET LR10 LR11 ;;
    INC LR2 128 ; SET LR15 CR0 ; SET LR7 CR0 ;;
    ADD LR12 LR2 LR2 ;;
    INC LR15 {{ 2 * blocks }} ; INC LR7 {{ 4 * blocks }} ;;
    SET LR6 CR0 ; LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR12 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR2 ;;
    {% for i in range(blocks) %}
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.RC.VV LR2 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR6 {{ cr.tmp }} ; INC LR6 1 ;;
    MULT.RC.VV LR2 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
    MULT.RC.VV LR12 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; INC LR6 1 ;;
    SET LR3 LR1 ;;
    {{ pair(cr.tmp, 'LR3') }}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR15 {{ cr.affine }} ;;
    SET LR3 LR12 ;;
    INC LR3 128 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ; INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR3 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; LD.MULT R0 LR15 {{ cr.affine }} ; INC LR15 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; DEC LR1 1 ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; INC LR15 1 ;;
    {{ addpair(cr.affine, 'LR7') }}
    {{ store(cr.out0, 'LR10', act_out0 | default('identity'), cr.qf_out0 ~ '.L') }} ;;
    INC LR10 1 ;;
    {% endfor %}
    SET LR11 LR10 ; INC LR9 1 ; INC LR8 1 ;;
    ADDBI LRD4 1 ;;
    BGE.S LR9 {{ cr.s0_m }} finish ;;
    SET LR1 CR0 ;;
    INC LR1 128 ;;
    BLT.S LR8 LR1 token ;;
    SET LR8 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    {% for i in range((2*s0_n + 254)//255) %}
    INC LR14 {{ [255, 2*s0_n - i*255] | min }} ;;
    {% endfor %}
    B token ;;
finish:
    HALT ;;
