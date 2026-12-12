{% set full = cr.dss ~ '.L' %}
{% set single = cr.dss ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set kc = (k + 127) // 128 %}
{% set resident = kc if kc <= 4 else 3 %}
{% set fast = in0_d0 == 1 and in0_d1 == 1 and kc <= 32 %}
{% set slots = ['LR0', 'LR12', 'LR14', 'LR15'] %}
{% macro number(r, val) %}
    SET {{r}} CR0 ;;
{% if 0 < val <= 128 %}
    INC {{r}} {{val}} ;;
{% elif val > 128 %}
{% for bit in range(val.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (val // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
{% endfor %}
{% endif %}
{% endmacro %}
{# LR4 advances through one channel; LR2 is the input row, LR3 the destination lane. #}
{% macro dot(tag) %}
{% if fast %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    MULT.EE LR0 CR1 0 LR0 {{full}} {{iq}} ; AGG.SUM.FIRST LR3 {{single}} ; LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
{% for c in range(kc) %}
{% if c >= resident %}
    LD.MULT.CYCLIC LR5 {{cr.in0}} LR15 ; INC LR5 1 ;;
{% endif %}
    MULT.RC.VV {{ slots[c] if c < resident else 'LR15' }} R0 0 LR0 {{full}} {{iq}} ; AGG.SUM LR3 {{full}}{% if not loop.last %} ; LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1{% endif %}{% if loop.last and kc > resident %} ; SET LR5 LR6{% endif %} ;;
{% endfor %}
{% else %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ; SET LR5 LR2 ;;
    MULT.EE LR0 CR1 0 LR0 {{full}} {{iq}} ; AGG.SUM.FIRST LR3 {{single}} ; LD.MULT.CYCLIC LR5 {{cr.in0}} LR0 ;;
{% if kc <= 32 %}
{% for c in range(kc) %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{iq}} ; AGG.SUM LR3 {{full}}{% if not loop.last %} ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{cr.in0}} LR0{% endif %} ;;
{% endfor %}
{% else %}
    {{ number('LR6', kc-1) }}
{{tag}}_chunk:
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{iq}} ; AGG.SUM LR3 {{full}} ; BEQ LR6 CR0 {{tag}}_end ;;
    LD.MULT.CYCLIC LR5 {{cr.in0}} LR0 ; INC LR5 1 ; DEC LR6 1 ; B {{tag}}_chunk ;;
{{tag}}_end:
{% endif %}
{% endif %}
{% endmacro %}
{% macro cache(idx, batches, heads, tokens, width, first, act) %}
{% set label = 'cache' ~ idx %}
{% set src = cr['in' ~ idx] %}
{% set dst = cr['out' ~ idx] %}
{% set qi = cr['qf_in' ~ idx] ~ '.L' %}
{% set qo = cr['qf_out' ~ idx] ~ '.L' %}
    SET LR11 CR0 ; SET LR7 CR0 ; SET LR2 CR0 ;;
    {{ number('LR4', first * (kc+1)) }}
    DEC LR7 1 ; DEC LR4 1 ;;
    {{ number('LR8', batches*heads) }}
    {{ number('LR10', width) }}
    {{ number('LR2', heads) }}
    {{ number('LR13', 2) }}
{{label}}_head:
    SET LR1 LR11 ;;
{% if tokens // 2 %}
    {{ number('LR9', tokens // 2 - 1) }}
    LD.MULT R0 LR1 {{src}} ;;
{{label}}_copy:
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.STRIDE 64 off on LR0 ; ADD LR1 LR1 LR2 ; LD.MULT R0 LR1 {{src}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.STRIDE 64 off on LR13 ; BEQ LR9 CR0 {{label}}_copied ;;
    ACTIVATE.QUANTIZE {{act}} {{full}} {{qo}} {{dst}} LR7 ; INC LR7 1 ; LD.MULT R0 LR1 {{src}} ; ADD LR1 LR1 LR2 ; DEC LR9 1 ; B {{label}}_copy ;;
{{label}}_copied:
    ACTIVATE.QUANTIZE {{act}} {{full}} {{qo}} {{dst}} LR7 ; INC LR7 1 ;;
{% endif %}
{% if tokens % 2 %}
    {% if tokens // 2 %}ADD LR1 LR1 LR2 ;{% endif %} LD.MULT R0 LR1 {{src}} ; SET LR3 LR10 ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
{% else %}
    SET LR3 CR0 ;;
    MULT.VE LR0 CR0 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ;;
{% endif %}
    SET LR9 LR10 ;;
{% if not fast %}
    SET LR2 CR0 ;;
{% endif %}
{{label}}_append:
    {{ dot(label) }}
    INC LR3 1 ; DEC LR9 1 ; BNE LR9 CR1 {{label}}_append ;;
{% if not fast %}
    {{ number('LR2', heads) }}
{% endif %}
    ACTIVATE.QUANTIZE {{act}} {{full}} {{qo}} {{dst}} LR7 ; INC LR7 1 ; INC LR11 1 ; DEC LR8 1 ; BNE LR8 CR1 {{label}}_head ;;
{% endmacro %}
{% if fast %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR7 CR0 ;;
    SET LR4 CR0 ; SET LR1 CR0 ; DEC LR7 1 ;;
    DEC LR4 1 ;;
{% for c in range(1, [kc, 4]|min) %}
    {{ number(slots[c], 128*c) }}
{% endfor %}
{% for c in range(resident) %}
    LD.MULT.CYCLIC LR1 {{cr.in0}} {{slots[c]}} ;;
    INC LR1 1 ;;
{% endfor %}
{% if kc > resident %}
    DEC LR1 1 ;;
    SET LR6 LR1 ; SET LR5 LR1 ;;
{% endif %}
    {{ number('LR11', n) }}
channel:
    {{ dot('query_fast') }}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{single}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ; DEC LR11 1 ; BNE LR11 CR1 channel ;;
{% else %}
    SET LR0 CR0 ; SET LR7 CR0 ; SET LR12 CR0 ;;
    DEC LR7 1 ;;
    {{ number('LR15', in0_d0) }}
batch:
    SET LR11 LR12 ;;
    {{ number('LR14', n) }}
    SET LR13 CR0 ;; DEC LR13 1 ;;
channel:
    SET LR2 LR11 ; SET LR3 CR0 ;;
{% if in0_d1 > 1 %}
    MULT.VE LR0 CR0 0 LR0 {{full}} {{iq}} ; ACC.ADD.FIRST ;;
{% endif %}
    {{ number('LR9', in0_d1) }}
    {{ number('LR10', 127) }}
query_dot:
    SET LR4 LR13 ;;
    {{ dot('query') }}
    DEC LR9 1 ; BEQ LR9 CR1 query_tail ;;
    INC LR3 1 ; INC LR2 {{kc}} ; BLT.S LR3 LR10 query_dot ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ; SET LR3 CR0 ; B query_dot ;;
query_tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{single if in0_d1 == 1 else full}} {{cr.qf_out0}}.L {{cr.out0}} LR7 ; INC LR7 1 ; SET LR13 LR4 ; DEC LR14 1 ; BNE LR14 CR1 channel ;;
    SET LR12 LR2 ;; INC LR12 {{kc}} ; DEC LR15 1 ; BNE LR15 CR1 batch ;;
{% endif %}
{% set v = in2_d1*in2_d3 %}
{% set kk = in1_d1*in1_d3 %}
{{ cache('1', in1_d0, in1_d1, in1_d2, in1_d3, [0, n-v-kk]|max, act_out1|default('identity')) }}
{{ cache('2', in2_d0, in2_d1, in2_d2, in2_d3, [0, n-v]|max, act_out2|default('identity')) }}
    HALT ;;
