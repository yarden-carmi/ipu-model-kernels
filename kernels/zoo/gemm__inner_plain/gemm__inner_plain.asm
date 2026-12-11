{# Keep the input's K lanes intact. Share each weight plane across a pair
   of M positions, reducing directly into their output lanes. #}
{% set chunks = (k + 127) // 128 %}
{% set act = act_out0 | default('identity') %}
{% macro weight(slot) %}LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1{% endmacro %}
{% macro input(ra, ptr) %}LD.MULT {{ ra }} {{ ptr }} {{ cr.in0 }} ; INC {{ ptr }} 1{% endmacro %}
{% macro dot(slot, ra, lane) %}MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM {{ lane }} {{ cr.full }}.L{% endmacro %}
{% macro chunk(paired, next, branch='') %}
{% if not paired %}
    {{ weight('LR0') }} ;;
{% endif %}
    {{ dot('LR0', 'R0', 'LR7') }} ; {{ weight('LR1') }} ;;
    {{ finish(paired, next, branch) }}
{% endmacro %}
{% macro finish(paired, next, branch='') %}
{% if paired %}
    {{ dot('LR0', 'R1', 'LR10') }}{% if next %} ; {{ weight('LR0') }}{% endif %} ;;
{% endif %}
    {{ dot('LR1', 'R0', 'LR7') }}{% if next %} ; {{ input('R0', 'LR2') }}{% endif %}{% if not paired %}{{ branch }}{% endif %} ;;
{% if paired %}
    {{ dot('LR1', 'R1', 'LR10') }}{% if next %} ; {{ input('R1', 'LR3') }}{% endif %}{{ branch }} ;;
{% endif %}
{% endmacro %}
{% macro rows(label, paired, final_branch='') %}
{{ label }}:
    SUB LR4 LR11 CR1 ; SUB LR2 LR8 CR1 ; ADD LR8 LR8 {{ cr.chunks }} ;;
{% if paired %}
    SUB LR3 LR8 CR1 ; ADD LR8 LR8 {{ cr.chunks }} ;;
{% endif %}
    {{ input('R0', 'LR2') }}{% if chunks > 32 %} ; DEC LR8 1{% endif %} ;;
{% if paired %}
    {{ input('R1', 'LR3') }} ;;
    {{ weight('LR0') }} ;;
{% endif %}
{% if chunks <= 32 %}
{% for j in range(chunks) %}
    {{ chunk(paired, not loop.last, final_branch if loop.last else '') }}
{% endfor %}
{% else %}
{{ label }}_chunk:
{% if not paired %}
    {{ weight('LR0') }} ;;
{% endif %}
    {{ dot('LR0', 'R0', 'LR7') }} ; {{ weight('LR1') }} ; BEQ {{ 'LR3' if paired else 'LR2' }} LR8 {{ label }}_final ;;
    {{ finish(paired, true, ' ; B ' ~ label ~ '_chunk') }}
{{ label }}_final:
    {{ finish(paired, false) }}
    INC LR8 1 ;;
{% endif %}
{% endmacro %}

{% if in0_d1 < 128 and 128 % in0_d1 == 0 %}
    SET LR0 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    SET LR14 {{ cr.batches }} ; SET LR1 CR0 ;;
    INC LR1 128 ;;
batch_packed:
    SET LR12 {{ cr.n }} ; SET LR11 CR0 ; SET LR5 CR0 ;;
packed_init:
    SET LR7 CR0 ; SET LR10 CR1 ;;
{% if bias %}
    LD.MULT R0 LR5 {{ cr.b }} ; SET LR3 LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR3 1 ; LD.MULT R0 LR3 {{ cr.b }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
packed_channel:
    SET LR8 LR13 ; SET LR6 CR0 ;;
    INC LR6 {{ in0_d1 // 2 }} ;;
{% if in0_d1 > 1 %}
    {{ rows('packed_pair', true, ' ; DEC LR6 1') }}
    INC LR7 2 ; INC LR10 2 ; BNE LR6 CR0 packed_pair ;;
{% endif %}
{% if in0_d1 % 2 == 1 %}
    {{ rows('packed_single', false) }}
    INC LR7 1 ; INC LR10 1 ;;
{% endif %}
    ADD LR11 LR11 {{ cr.wstep }} ; DEC LR12 1 ;;
    BEQ LR12 CR0 packed_last ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
    BLT.S LR7 LR6 packed_channel ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; INC LR5 2 ;;
    INC LR15 1 ; B packed_init ;;
packed_last:
    ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; SET LR13 LR8 ; DEC LR14 1 ;;
    INC LR15 1 ;;
    BNE LR14 CR0 batch_packed ;;
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR13 CR0 ;;
    SET LR14 {{ cr.batches }} ; SET LR15 CR0 ; INC LR1 128 ;;
    DEC LR15 1 ;;
batch:
    SET LR12 {{ cr.n }} ; SET LR11 CR0 ; SET LR5 CR0 ;;
channel:
    SET LR9 {{ cr.groups }} ; SET LR8 LR13 ;;
group:
    SET LR7 CR0 ; SET LR10 CR1 ; INC LR15 1 ;;
    SET LR6 CR0 ; BNE LR9 CR1 full_group ;;
    SET LR6 {{ cr.lastrows }} ; B group_init ;;
full_group:
    INC LR6 128 ;;
group_init:
{% if bias %}
    LD.MULT R0 LR5 {{ cr.b }} ; SET LR3 LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.b }} ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ;;
{% endif %}
{% if in0_d1 > 1 %}
{% if in0_d1 % 128 == 1 %}
    BEQ LR6 CR1 single ;;
{% endif %}
    {{ rows('pair', true) }}
    INC LR7 2 ; INC LR10 2 ;;
    BLT.S LR10 LR6 pair ;;
{% endif %}
{% if in0_d1 % 2 == 1 %}
{% if in0_d1 > 1 %}
    BEQ LR7 LR6 group_store ;;
{% endif %}
    {{ rows('single', false) }}
{% endif %}
group_store:
    DEC LR9 1 ;;
    BEQ LR9 CR0 last_group ;;
    ACTIVATE.QUANTIZE {{ act }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; B group ;;
last_group:
    ACTIVATE.QUANTIZE {{ act }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR15 ; ADD LR11 LR11 {{ cr.wstep }} ; DEC LR12 1 ; INC LR5 2 ;;
    BNE LR12 CR0 channel ;;
    SET LR13 LR8 ; DEC LR14 1 ;;
    BNE LR14 CR0 batch ;;
    HALT ;;
{% endif %}
