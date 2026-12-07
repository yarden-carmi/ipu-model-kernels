{% set block_count = (k+31)//32 %}
{% set w = cr.w if bias else cr.w_unbiased %}
{% set residuals = 0 if not bias else (16 if k <= 16 else (32 if k <= 64 and out0_d3 % 128 != 0 else (20 if k <= 64 else 22))) %}
{% set linear = bias and out0_d3 % 128 == 0 %}
{# Whole-row planes need no group-boundary tests. Their final group can
   still have allocated padding rows, cleared after the feature. #}
{% macro store(ds, act=act_out0 | default('identity')) %}ACTIVATE.QUANTIZE {{ act }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5{% endmacro %}
{% macro mac(scalar, first=false) %}MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if first %}.FIRST{% endif %}{% endmacro %}
{% macro advance() %}ADD LR6 LR6 {{ cr.pitch }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0{% endmacro %}
{% if linear and k == 64 %}
{# Keep the bias row resident and wrap the coefficient stream on
   the final MAC, so the next spatial row starts without a setup bubble. #}
{% macro shallow_block(last, mode) %}
{% for j in range(32) %}
{% set dual = j == 31 or (j < (18 if last else 17) if mode == 'dense' else ((j % 3 == 0 and (j not in [6,9,12,15,21,24,27] or (mode == 'alternate' and j in [24,27])) and (last or j != 3) and (not last or j != 18)) or (last and j in ([1,2] if mode == 'alternate' else [4,8])))) %}
    {{ mac('LR1') }} ; INC LR1 1 {% if last and loop.last %}; SET LR6 LR11 ; ADD LR7 LR10 CR1{% elif loop.first %}; INC LR7 1 ; SET LR2 {{ cr.blocks }}.H ; LD.MULT R1 LR7 {{ w }}{% elif loop.last %}; INC LR7 1 ; LD.MULT R0 LR7 {{ w }}{% elif not dual %}; {{ advance() }} ; INC LR2 1{% endif %} ;;
{% if dual %}
    {{ mac('LR2') }} ; INC LR2 1 {% if last and loop.last %}; LD.MULT R0 LR7 {{ w }} ; {{ store(cr.full) }} ; INC LR5 1 ; DEC LR3 1 ; BNE LR3 CR1 shallow_{{ mode }}{% else %}; {{ advance() }}{% if loop.last %}; SUB LR1 LR0 CR1{% elif last and j == 0 %}; INC LR11 1{% endif %}{% endif %} ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ; SET LR8 CR0 ;;
    INC LR8 128 ;;
shallow_batch:
    SET LR9 {{ cr.n }} ; SET LR10 CR0 ;;
shallow_feature:
    SET LR11 LR4 ; SET LR3 LR15 ; LD.MULT.CYCLIC LR10 {{ w }} LR8 ;;
    SET LR6 LR4 ; ADD LR7 LR10 CR1 ; SET LR1 CR0 ; LD.MULT R0 LR7 {{ w }} ;;
{% if n == 32 %}
    INC LR1 29 ;;
{% for mode in ['dense','dense','dense','alternate','dense','dense','dense','alternate','dense','dense'] %}
    BEQ LR9 LR1 shallow_{{ mode }}{% if not loop.last %} ; DEC LR1 {{ [2,1,1,2,5,1,1,2,4][loop.index0] }}{% endif %} ;;
{% endfor %}
{% endif %}
{% for mode in (['sparse','alternate','dense'] if n == 32 else ['dense']) %}
shallow_{{ mode }}:
    MULT.RC.VE LR8 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ; SUB LR1 LR0 CR1 ; SET LR2 {{ cr.blocks }}.H ;;
    {{ shallow_block(false, mode) }}
    {{ shallow_block(true, mode) }}
{% if not loop.last %}    B shallow_complete ;;
{% endif %}
{% endfor %}
shallow_complete:
{% if (9*out0_d3+127)//128 != ((((out0_d2-1)%9+1)*out0_d3+127)//128) %}
    SET LR3 {{ cr.width }} ;;
    SUB LR3 LR3 {{ cr.last_width }} ;;
shallow_pad:
    {{ store(cr.empty, 'identity') }} ; INC LR5 1 ; DEC LR3 1 ; BNE LR3 CR1 shallow_pad ;;
{% endif %}
    INC LR10 5 ; DEC LR9 1 ; BNE LR9 CR1 shallow_feature ;;
    ADD LR4 LR4 LR14 ; DEC LR12 1 ; BNE LR12 CR1 shallow_batch ;;
    HALT ;;
{% else %}
{% macro block(taps, last=false) %}
{# The first primary MAC prefetches the residual row; the last primary
   MAC prefetches the next block while the last residual still uses R1. #}
{% if not residuals %}
    SUB LR1 LR0 CR1 ;;
{% endif %}
{% for j in range(taps) %}
{% set dual = residuals and (loop.last or j < residuals-1-(10 if last and k >= 256 else 0)) %}
{% set more = not last or not loop.last %}
    {{ mac('LR1') }} ; {% if residuals and loop.first %}SET LR1 CR0 ; INC LR7 1 ; LD.MULT R1 LR7 {{ w }} ; SET LR2 {{ cr.blocks }}.H{% else %}INC LR1 1 {% if residuals and loop.last and not last %}; INC LR7 1 ; LD.MULT R0 LR7 {{ w }}{% elif not dual %}{% if more %}; {{ advance() }}{% endif %}{% if residuals %}; INC LR2 1{% endif %}{% endif %}{% endif %}{% if linear and last and loop.last and taps > 1 %}; INC LR11 1{% endif %} ;;
{% if dual %}
    {{ mac('LR2') }} ; INC LR2 1 {% if more %}; {{ advance() }}{% endif %}{% if loop.last and not last %}; DEC LR8 1 ; BNE LR8 CR1 block_loop{% elif loop.last and linear %}; {{ store(cr.full) }} ; INC LR5 1 ; DEC LR3 1 ; BNE LR3 CR1 row_loop{% elif loop.last %}; BEQ LR3 CR1 group_end{% endif %} ;;
{% endif %}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
batch_loop:
    SET LR9 {{ cr.n }} ; SET LR10 CR0 ;;
feature_loop:
{% if linear %}
    SET LR11 LR4 ; SET LR3 LR15 ;;
{% else %}
    SET LR11 LR4 ; SET LR15 LR13 ; SET LR3 {{ cr.width }} ;;
group_loop:
    BNE LR15 CR1 row_loop ;;
    SET LR3 {{ cr.last_width }} ;;
{% endif %}
row_loop:
{% if bias %}
    SET LR6 LR11 ; SET LR7 LR10 ; LD.MULT.CYCLIC LR7 {{ w }} LR0 {% if linear and k % 32 == 1 %}; INC LR11 1{% endif %} ;;
    {{ mac('CR1', true) }} ; INC LR7 1 ; LD.MULT.CYCLIC LR7 {{ w }} LR0 ;;
    {{ mac('CR1') }} ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    INC LR7 1 ; LD.MULT R0 LR7 {{ w }} ; SUB LR1 LR0 CR1 ; SET LR8 {{ cr.blocks }}.L ;;
{% else %}
    SET LR6 LR11 ; SET LR7 LR10 ; LD.MULT R0 LR7 {{ w }} ;;
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
{% endif %}
{% if block_count > 1 %}
{% if not residuals %}
    SET LR8 {{ cr.blocks }}.L ;;
{% endif %}
block_loop:
    {{ block(32) }}
{% if not residuals %}
    INC LR7 2 ; LD.MULT R0 LR7 {{ w }} ;;
    DEC LR8 1 ; BNE LR8 CR1 block_loop ;;
{% endif %}
{% endif %}
    {{ block((k-1)%32+1, true) }}
{% if not linear %}
{% if not residuals %}    BEQ LR3 CR1 group_end ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR11 1 ; DEC LR3 1 ; B row_loop ;;
group_end:
    BEQ LR15 CR1 feature_end ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.packed }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; INC LR11 1 ; DEC LR15 1 ;;
    SET LR3 {{ cr.width }} ; B group_loop ;;
feature_end:
    {{ store(cr.tail) }} ; INC LR5 1 ;;
{% endif %}
    ADD LR10 LR7 CR1 ; DEC LR9 1 ;;
{% if not residuals %}    INC LR10 1 ;;
{% endif %}
{% if (9*out0_d3+127)//128 != ((((out0_d2-1)%9+1)*out0_d3+127)//128) %}
    SET LR3 {{ cr.width }} ;;
    SUB LR3 LR3 {{ cr.last_width }} ;;
pad_loop:
    ACTIVATE.QUANTIZE identity {{ cr.empty }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ; DEC LR3 1 ; BNE LR3 CR1 pad_loop ;;
{% endif %}
    BNE LR9 CR0 feature_loop ;;
    ADD LR4 LR4 LR14 ; DEC LR12 1 ; BNE LR12 CR1 batch_loop ;;
    HALT ;;
{% endif %}
