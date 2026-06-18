/*
 * Copyright (c) 2025 - 2026 ThorVG project. All rights reserved.

 * Permission is hereby granted, free of charge, to any person obtaining a copy
 * of this software and associated documentation files (the "Software"), to deal
 * in the Software without restriction, including without limitation the rights
 * to use, copy, modify, merge, publish, distribute, sublicense, and/or sell
 * copies of the Software, and to permit persons to whom the Software is
 * furnished to do so, subject to the following conditions:

 * The above copyright notice and this permission notice shall be included in all
 * copies or substantial portions of the Software.

 * THE SOFTWARE IS PROVIDED "AS IS", WITHOUT WARRANTY OF ANY KIND, EXPRESS OR
 * IMPLIED, INCLUDING BUT NOT LIMITED TO THE WARRANTIES OF MERCHANTABILITY,
 * FITNESS FOR A PARTICULAR PURPOSE AND NONINFRINGEMENT. IN NO EVENT SHALL THE
 * AUTHORS OR COPYRIGHT HOLDERS BE LIABLE FOR ANY CLAIM, DAMAGES OR OTHER
 * LIABILITY, WHETHER IN AN ACTION OF CONTRACT, TORT OR OTHERWISE, ARISING FROM,
 * OUT OF OR IN CONNECTION WITH THE SOFTWARE OR THE USE OR OTHER DEALINGS IN THE
 * SOFTWARE.
 */

import Foundation

import ThorVG

/// Registers a font with ThorVG's global font registry from in-memory data, so
/// Lottie text layers that reference it by name can be rasterized.
///
/// This wraps the C API `tvg_font_load_data`. It is exposed from inside the
/// `ThorVGSwift` target — which links the ThorVG binary directly — because a
/// direct C reference from a downstream Swift package can't link the symbol out
/// of the transitively-linked binary target.
public enum FontLoader {

    /// Loads a scalable font (TTF/OTF) into ThorVG's global registry under
    /// `name`; Lottie text layers naming that font then render with it.
    ///
    /// - Parameters:
    ///   - name: The family name Lottie documents reference (e.g. `"Arial"`).
    ///           Pass an empty string to *unload* a previously loaded font.
    ///   - data: The raw font file bytes. ThorVG copies them, so `data` need not
    ///           outlive the call.
    ///   - mimeType: Optional format hint (e.g. `"font/ttf"`); `nil` lets ThorVG
    ///           infer from the bytes.
    /// - Returns: `true` on success; `false` if ThorVG rejected the data.
    @discardableResult
    public static func loadData(name: String, data: Data, mimeType: String? = nil) -> Bool {
        data.withUnsafeBytes { raw -> Bool in
            guard let base = raw.bindMemory(to: CChar.self).baseAddress else { return false }
            let result = name.withCString { cName -> Tvg_Result in
                if let mimeType {
                    return mimeType.withCString { cMime in
                        tvg_font_load_data(cName, base, UInt32(data.count), cMime, true)
                    }
                }
                return tvg_font_load_data(cName, base, UInt32(data.count), nil, true)
            }
            return result == TVG_RESULT_SUCCESS
        }
    }
}
