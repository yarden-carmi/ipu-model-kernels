{% macro next_coeff() %}INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0{% endmacro %}
{% macro mac(src, op='ACC.ADD') %}MULT.RC.VE LR0 {{ src }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; {{ op }}{% endmacro %}
{% macro packed_finish(inline=false) %}
{% if inline %}
    INC LR2 1 ; BLT.S LR2 LR1 packed_pixel ;;
{% else %}
    INC LR3 1 ; ACTIVATE.QUANTIZE generic {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR2 1 ; BLT.S LR2 LR1 packed_pixel ;;
    {% endif %}
    {{ next_tile() }}
{% if not inline %}
packed_full_store:
    INC LR3 1 ; ACTIVATE.QUANTIZE generic {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B packed_block ;;
{% endif %}
{% endmacro %}
{% macro next_tile() %}
    INC LR9 8 ;;
    BLT.S LR9 {{ cr.pixels }} packed_tile ;;
    INC LR13 1 ; DEC LR10 1 ; DEC LR12 1 ;;
    BEQ LR10 CR0 packed_end ;;
    BNE LR12 CR0 packed_group ;;
    ADD LR13 LR13 {{ cr.batch_skip }} ; SET LR12 {{ cr.plane }} ; B packed_group ;;
packed_end:
    HALT ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR3 CR0 ; SET LR5 CR0 ;;
    DEC LR3 1 ; SET LR11 CR0 ; SET LR12 {{ cr.plane }} ;;
{% for i in range(5) %}
    {% if i %}INC LR11 1 ; {% endif %}LD.LUT {{ i }} {{ cr.lut }} LR11 ;;
{% endfor %}
{% if narrow_pair %}
{% macro pair_mac(slot, src, op='ACC.ADD') %}MULT.RC.VE {{ slot }} {{ src }} 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; {{ op }}{% endmacro %}
{% macro pair_coeff(slot) %}INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} {{ slot }}{% endmacro %}
    INC LR1 128 ; INC LR7 64 ; SET LR11 CR0 ;;
    ADD LR4 LR1 LR1 ; SET LR14 {{ cr.pixels }} ; INC LR11 192 ;;
    ADD LR6 LR4 LR1 ; DEC LR14 1 ; LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR4 ;;
    SET LR8 CR1 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR6 ;;
pair_group:
    SET LR9 CR0 ;;
pair_pixel:
    SET LR8 CR1 ; SET LR2 LR5 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
    {{ pair_mac('LR4', 'CR1', 'ACC.ADD.FIRST') }} ; {{ pair_coeff('LR0') }} ; ADD LR15 LR9 LR1 ;;
    {{ pair_mac('LR6', 'CR1') }} ; {{ pair_coeff('LR1') }} ;;
{% for pair in range(k // 2) %}
    {{ pair_mac('LR0', 'LR9') }} ; ADD LR2 LR2 {{ cr.plane }} ; LD.MULT R1 LR2 {{ cr.in0 }} ;;
    {{ pair_mac('LR1', 'LR9') }} {% if not loop.last %}; ADD LR2 LR2 {{ cr.plane }} ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
    {{ pair_mac('LR7', 'LR15') }} {% if not loop.last %}; {{ pair_coeff('LR0') }}{% endif %} ;;
    {{ pair_mac('LR11', 'LR15') }} ; {% if loop.last %}INC LR3 1 ; ACTIVATE.QUANTIZE generic {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR9 1 ; BLT.S LR9 LR14 pair_pixel{% else %}{{ pair_coeff('LR1') }}{% endif %} ;;
{% endfor %}
    INC LR5 1 ; DEC LR10 1 ; DEC LR12 1 ; BEQ LR10 CR1 pair_end ;;
    BNE LR12 CR0 pair_group ;;
    ADD LR5 LR5 {{ cr.batch_skip }} ; SET LR12 {{ cr.plane }} ; B pair_group ;;
pair_end:
    HALT ;;
{% elif grouped %}
{# Gather six panels of inputs and one panel of correction sums. The two
   final panels sit at offsets 256 and 384, so the preceding tap can use
   the same LR to select its cached coefficient and load the next panel. #}
{% macro gather(count, region, step, final=true) %}
{% for j in range(count) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0
    {% if loop.first %}; SET LR6 LR14 ; SET LR7 LR15{% else %}; ADDBI LRD6 8{% endif %}
    {% if count == 16 and j == 14 %}; INC LR11 1{% endif %}
    {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ cr.tail_ds if count == 7 else cr.full_ds }}.L {{ cr.qf_in0 }}.L {{ cr.panel }} LR11{% endif %}
    {% if not loop.last or not final %}; {{ step }} ; LD.MULT R0 LR2 {{ region }}{% endif %} ;;
{% endfor %}
{% endmacro %}
{# Stage spatial vectors of channel sums once per input stripe. #}
    SET LR13 CR0 ; SET LR1 CR0 ;;
    INC LR1 128 ;;
packed_group:
    SET LR9 CR0 ; SET LR2 LR13 ; SET LR11 CR0 ;;
    INC LR11 7 ; SET LR8 CR0 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% macro channel_sum(count) %}
{% for t in range(count) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if loop.first %}.FIRST{% endif %}
    {% if loop.last %}; ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L {{ cr.panel }} LR11 ; INC LR11 1{% if count == 14 %} ; DEC LR8 1{% endif %}
    {% else %}; ADD LR2 LR2 {{ cr.plane }} ; LD.MULT R0 LR2 {{ cr.in0 }}{% endif %} ;;
{% endfor %}
{% endmacro %}
    INC LR8 6 ;;
sum_group:
    {{ channel_sum(14) }}
    ADD LR2 LR2 {{ cr.plane }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; BNE LR8 CR0 sum_group ;;
    {{ channel_sum(12) }}
packed_tile:
    SET LR4 LR14 ; SET LR5 LR15 ; SET LR2 LR13 ;;
    ADDB LRD4 LR9 ; SET LR11 CR0 ;;
    DEC LR11 1 ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
{% for p in range(6) %}
    {% if p == 5 %}INC LR11 251 ;;
    {% endif %}
    {{ gather(16, cr.in0, 'ADD LR2 LR2 ' ~ cr.plane, loop.last) }}
{% endfor %}
    SET LR2 CR0 ; SET LR11 CR0 ;;
    INC LR2 8 ; INC LR11 192 ; LD.MULT R0 LR2 {{ cr.panel }} ;;
    INC LR11 192 ;;
    {{ gather(7, cr.panel, 'INC LR2 1') }}
    SET LR2 CR0 ; SET LR6 {{ cr.blocks }} ; SET LR8 CR0 ; LD.MULT R1 LR2 {{ cr.panel }} ;;
    DEC LR8 1 ; ADD LR7 LR1 LR1 ;;
packed_block:
    {# Pin the bias and the last coefficients of panels 4 and 5 for all
       eight pixels; stream the other coefficients through slot zero. #}
    INC LR8 1 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR1 ; SET LR2 CR0 ; INC LR3 1 ;;
    INC LR8 80 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR7 ; SUB LR5 LR3 {{ cr.blocks }} ;;
    ADD LR11 LR1 LR7 ; INC LR8 16 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR11 ;;
    DEC LR8 95 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; DEC LR6 1 ; SET LR11 CR0 ;;
packed_pixel:
    MULT.RC.VE LR1 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ADD LR4 LR2 LR1 ; SET LR11 CR1 ; LD.MULT R0 LR11 {{ cr.panel }} ;;
{% for p in range(7) %}
    {% if 1 < p < 5 %}INC LR11 1 ; SET LR4 LR2 ; LD.MULT R0 LR11 {{ cr.panel }} ;;{% endif %}
    {% set last_panel = loop.last %}
{% for j in range(7 if last_panel else 16) %}
    {% if p in [4,5] and j == 15 %}MULT.RC.VE LR11 LR4 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT R0 LR11 {{ cr.panel }}
    {% elif p in [4,5] and j == 14 %}{{ mac('LR4') }} ; INC LR8 2 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0
    {% else %}{{ mac('LR4') }}{% if not (last_panel and loop.last) %} ; {{ next_coeff() }}{% endif %}{% endif %}
    {% if loop.first and p in [1,5,6] %}; SET LR4 LR2{% endif %}
    {% if last_panel and j == 1 %}; SET LR11 CR0{% endif %}
    {% if last_panel and j == 2 %}; INC LR11 8{% endif %}
    {% if last_panel and j == 4 %}; INC LR2 1{% endif %}
    {% if p == 4 and j == 14 %}; SET LR11 LR7{% endif %}
    {% if p == 5 and j == 14 %}; ADD LR11 LR1 LR7{% endif %}
    {% if not loop.first %}; INC LR4 8{% endif %}{% if loop.last and last_panel %}
     ; DEC LR8 102 ; LD.MULT.CYCLIC LR8 {{ cr.coeff }} LR0 ; ADD LR5 LR5 {{ cr.blocks }} ; ACTIVATE.QUANTIZE generic {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; BLT.S LR2 LR11 packed_pixel{% endif %} ;;
{% endfor %}
{% endfor %}
    INC LR8 102 ; BNE LR6 CR0 packed_block ;;
    SET LR3 LR5 ;;
    {{ next_tile() }}
{% elif packed %}
    {% set hot = short_coeff and n == 128 %}
    INC LR1 {{ 8 if hot else 7 }} ; SET LR13 CR0 ;;
packed_group:
    SET LR9 CR0 ;;
packed_tile:
    SET LR4 LR14 ; SET LR5 LR15 ; SET LR2 LR13 ;;
    ADDB LRD4 LR9 ; SET LR11 CR0 ; SET LR8 {{ cr.k }} ; LD.MULT R0 LR2 {{ cr.in0 }} ;;
gather_group:
    SET LR6 LR14 ; SET LR7 LR15 ;;
{% for tap in range(16) %}
    MULT.VE LR0 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD4 LRD6 0 ;
    {% if loop.last %}ADDBI LRD6 8 ; ACTIVATE.QUANTIZE identity {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L {{ cr.panel }} LR11{% else %}ADD LR2 LR2 {{ cr.plane }} ; LD.MULT R0 LR2 {{ cr.in0 }}{% if not loop.first %} ; ADDBI LRD6 8{% endif %}{% endif %} ;;
{% endfor %}
    INC LR11 1 ; DEC LR8 16 ;;
    BEQ LR8 CR0 gather_end ;;
    ADD LR2 LR2 {{ cr.plane }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; B gather_group ;;
gather_end:
    SET LR2 CR0 ;;
{% if hot %}
    SET LR7 CR0 ; LD.MULT R1 LR2 {{ cr.panel }} ;;
    INC LR7 128 ; SET LR11 CR1 ; LD.MULT R0 LR11 {{ cr.panel }} ;;
    ADD LR6 LR7 LR7 ; LD.MULT.CYCLIC LR0 {{ cr.coeff }} LR7 ;;
    SET LR8 CR1 ; LD.MULT.CYCLIC LR11 {{ cr.coeff }} LR6 ;;
{% else %}
{% if k <= 64 %}
    SET LR7 CR0 ; LD.MULT R1 LR2 {{ cr.panel }} ;;
    INC LR7 128 ;;
{% endif %}
{% endif %}
packed_pixel:
{% if hot %}
    MULT.RC.VE LR7 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; {{ next_coeff() }} ; ADD LR4 LR2 LR7 ;;
    MULT.RC.VE LR6 CR1 0 LR0 {{ cr.full_ds }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{% else %}
    SET LR6 {{ cr.blocks }} ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
packed_block:
    SET LR11 CR0 ; {% if k > 64 %}SET LR7 {{ cr.k }} ; {% endif %}{{ next_coeff() }} ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; {{ next_coeff() }} ; DEC LR6 1 ;;
{% endif %}
{% if k <= 64 %}
    {# Keep panel zero resident across all pixels and output blocks. #}
    {% if not hot %}{{ mac('CR1') }} ; {{ next_coeff() }} ; ADD LR4 LR2 LR7 ;;{% endif %}
{% for p in range(k // 16) %}
    {% if not loop.first and not hot %}INC LR11 1 ; LD.MULT R0 LR11 {{ cr.panel }} ; SET LR4 LR2 ;;{% endif %}
{% set final_panel = loop.last %}
{% for tap in range(16) %}
    {% set split = not short_coeff or p * 16 + tap < 24 %}
    {% if split %}
    {{ mac('LR4') }} ; {{ next_coeff() }}{% if not loop.first %} ; INC LR4 8{% elif hot and p %} ; SET LR4 LR2{% endif %} ;;
    {% endif %}
    {{ mac('LR4') }}{% if not split and not loop.first %} ; INC LR4 8{% endif %}{% if not (final_panel and loop.last) %} ; {{ next_coeff() }}{% if hot and final_panel and tap == 14 %} ; INC LR2 1{% endif %}{% elif hot %} ; DEC LR8 56 ; INC LR3 1 ; ACTIVATE.QUANTIZE generic {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; BLT.S LR2 LR1 packed_pixel{% elif n % 128 == 0 %} ; INC LR3 1 ; ACTIVATE.QUANTIZE generic {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; BNE LR6 CR0 packed_block{% else %} ; BNE LR6 CR0 packed_full_store{% endif %} ;;
{% endfor %}
{% endfor %}
    {% if hot %}{{ next_tile() }}{% else %}{{ packed_finish(n % 128 == 0) }}{% endif %}
{% else %}
    {{ mac('CR1') }} ; LD.MULT R0 LR11 {{ cr.panel }} ; SET LR4 LR2 ;;
panel_taps:
    {{ next_coeff() }} ; INC LR11 1 ; DEC LR7 16 ;;
{% for tap in range(16) %}
    {{ mac('LR4') }} ; {{ next_coeff() }} ;;
    {% if not loop.last %}
    {{ mac('LR5') }} ; {{ next_coeff() }} ; SET LR5 LR4 ; INC LR4 8 ;;
    {% else %}
    {{ mac('LR4') }} ; BEQ LR7 CR0 packed_store ;;
    LD.MULT R0 LR11 {{ cr.panel }} ; SET LR4 LR2 ; B panel_taps ;;
    {% endif %}
{% endfor %}
packed_store:
    BNE LR6 CR0 packed_full_store ;;
    {{ packed_finish() }}
{% endif %}
{% else %}
group:
    SET LR9 CR0 ;;
pixel:
    SET LR6 {{ cr.blocks }} ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
block:
    SET LR2 LR5 ; {{ next_coeff() }} ;;
    {{ mac('CR1', 'ACC.ADD.FIRST') }} ; {{ next_coeff() }} ; DEC LR6 1 ;;
    {{ mac('CR1') }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR7 CR0 ;;
{% if k > 1 %}
tap_loop:
    {{ next_coeff() }} ;;
    {{ mac('LR9') }} ; {{ next_coeff() }} ;;
    {{ mac('LR9') }} ; ADD LR2 LR2 {{ cr.plane }} ; LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR7 1 ; BLT.S LR7 LR14 tap_loop ;;
{% endif %}
    {{ next_coeff() }} ;;
    {{ mac('LR9') }} ; {{ next_coeff() }} ;;
    {{ mac('LR9') }} ;;
    BEQ LR6 CR0 last_block ;;
    INC LR3 1 ; ACTIVATE.QUANTIZE generic {{ cr.full_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; B block ;;
last_block:
    INC LR3 1 ; ACTIVATE.QUANTIZE generic {{ cr.tail_ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR9 1 ; BLT.S LR9 LR15 pixel ;;
    INC LR5 1 ; DEC LR10 1 ; DEC LR12 1 ; BEQ LR10 CR1 end ;;
    BNE LR12 CR0 group ;;
    ADD LR5 LR5 {{ cr.batch_skip }} ; SET LR12 {{ cr.plane }} ; B group ;;
end:
    HALT ;;
{% endif %}
