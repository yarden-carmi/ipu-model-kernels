{# Scalar AGG stencil from the width-lane path, now reducing input channels
   at each spatial tap and placing the result in a channel-local packed row. #}
{% set q = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set ds = cr.sizes ~ '.L' %}
{% set chunks = (cin + 127) // 128 %}
{% set digits = 5 %}
{% set ow = out0_d3 %}
{% set pack = [1, 128 // ow]|max %}
{% set cap = [128, pack * ow]|min %}
{% macro imm(r,v) %}
    SET {{r}} CR0 ;;
    {% for i in range(v.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (v // (2**i)) % 2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro tap(x) %}
    {% if padding %}
    BLT.S LR8 CR0 skip_{{x}} ;;
    BGE.S LR8 {{cr.bounds}}.L skip_{{x}} ;;
    {% endif %}
    SET LR9 LR13 ; SET LR12 CR0 ;;
    {% for bit in range(chunks.bit_length()) %}
    {% if (chunks // (2**bit)) % 2 %}ADD LR9 LR9 LR8 ;;{% endif %}
    {% if not loop.last %}ADD LR8 LR8 LR8 ;;{% endif %}
    {% endfor %}
    {# The x coordinate is kept in LR4; restore this tap's coordinate below. #}
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR6 {{cr.weights}} ;;
chunk_{{x}}:
    {% for d in range(digits) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ds}} {{q}} ; AGG.SUM LR5 {{ds}} ; INC LR6 1{% if not loop.last %} ; LD.MULT R0 LR6 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    {% if chunks > 1 %}
    INC LR12 1 ; INC LR9 1 ;;
    BLT.S LR12 {{cr.bounds}}.H more_{{x}} ;;
    B tapped_{{x}} ;;
more_{{x}}:
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR0 ;;
    LD.MULT R0 LR6 {{cr.weights}} ; B chunk_{{x}} ;;
tapped_{{x}}:
    {% endif %}
    {% if padding %}
    B next_{{x}} ;;
skip_{{x}}:
    ADD LR6 LR6 LR11 ;;
next_{{x}}:
    {% endif %}
    {% if x + 1 < kw %}SET LR8 LR4 ;; INC LR8 {{x+1}} ;;{% endif %}
{% endmacro %}
{% macro store(tail) %}
    {% set sd = (cr.sizes if not tail else cr.tail) ~ '.H' %}
    LD.MULT R0 LR0 {{cr.weights}} ;;
    SET LR15 CR1 ; SET LR9 CR0 ;;
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.MAX ; LD.MULT R0 LR15 {{cr.weights}} ;;
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; ACTIVATE.QUANTIZE generic {{sd}} {{oq}} {{cr.samples}} LR9 ; INC LR15 1 ; LD.MULT R0 LR15 {{cr.weights}} ;;
    {% for s in range(15) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD ; INC LR9 1 ; ACTIVATE.QUANTIZE generic {{sd}} {{oq}} {{cr.samples}} LR9 ;;
    {% endfor %}
    INC LR15 1 ; LD.MULT R0 LR15 {{cr.weights}} ; SET LR9 CR0 ;;
    LD.MULT.CYCLIC LR9 {{cr.samples}} LR0 ;;
    {% for s in range(16) %}
    MULT.RC.VE LR0 LR0 0 LR0 {{ds}} {{oq}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR9 1 ; LD.MULT.CYCLIC LR9 {{cr.samples}} LR0{% endif %} ;;
    {% endfor %}
    ACTIVATE.QUANTIZE identity {{sd}} {{oq}} {{cr.out0}} LR1 ; INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR1 1 ; DEC LR15 1 ;;
    INC LR2 4 ;;
    {% for i in range(5) %}LD.LUT {{i}} {{cr.lut}} LR15 ; INC LR15 1 ;;{% endfor %}
    {{imm('LR11', chunks * digits)}}
channel:
    SET LR3 CR0 ;;
    {% if padding %}DEC LR3 {{padding}} ;;{% endif %}
packed_row:
    SET LR5 CR0 ; SET LR15 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    {% for d in range(3) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR15 1 ; LD.MULT R0 LR15 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    SET LR4 CR0 ;;
    {% if padding %}DEC LR4 {{padding}} ;;{% endif %}
pixel:
    SET LR7 LR3 ; SET LR6 LR2 ; SET LR10 LR3 ;;
    INC LR6 3 ; INC LR10 {{kh}} ;;
ky:
    {% if padding %}
    BLT.S LR7 CR0 skip_y ;;
    BGE.S LR7 {{cr.tail}}.L skip_y ;;
    {% endif %}
    SET LR13 CR0 ; SET LR15 LR7 ; SET LR8 LR4 ;;
    {% set pitch = in0_d3 * chunks %}
    {% for b in range(pitch.bit_length()) %}
    {% if (pitch // (2**b)) % 2 %}ADD LR13 LR13 LR15 ;;{% endif %}
    {% if not loop.last %}ADD LR15 LR15 LR15 ;;{% endif %}
    {% endfor %}
    {% for x in range(kw) %}{{tap(x)}}{% endfor %}
    {% if padding %}
    B next_y ;;
skip_y:
    {% for x in range(kw) %}ADD LR6 LR6 LR11 ;;{% endfor %}
next_y:
    {% endif %}
    INC LR7 1 ;;
    BLT.S LR7 LR10 ky ;;
    INC LR5 1 ; INC LR4 {{stride}} ;;
    BGE.S LR4 {{cr.ends}}.L end_x ;;
    {% if ow > 128 %}
    BLT.S LR5 {{cr.capacity}}.L pixel ;;
    {{store(false)}}
    {# Reset bias but keep x when a wide row crosses a physical row boundary. #}
    SET LR5 CR0 ; SET LR15 LR2 ; LD.MULT R0 LR2 {{cr.weights}} ;;
    {% for d in range(3) %}
    MULT.EE LR0 CR1 0 LR0 {{ds}} {{q}} ; ACC.ADD{{'.FIRST' if loop.first else ''}}{% if not loop.last %} ; INC LR15 1 ; LD.MULT R0 LR15 {{cr.weights}}{% endif %} ;;
    {% endfor %}
    B pixel ;;
    {% else %}
    B pixel ;;
    {% endif %}
end_x:
    INC LR3 {{stride}} ;;
    {% if ow <= 128 %}
    BGE.S LR5 {{cr.capacity}}.L full ;;
    BGE.S LR3 {{cr.ends}}.H partial ;;
    SET LR4 CR0 ;;
    {% if padding %}DEC LR4 {{padding}} ;;{% endif %}
    B pixel ;;
full:
    {{store(false)}}
    B row_done ;;
    {% endif %}
partial:
    {{store(true)}}
row_done:
    BLT.S LR3 {{cr.ends}}.H packed_row ;;
    SET LR2 LR6 ; BLT.S LR6 {{cr.weight_end}} channel ;;
    HALT ;;
