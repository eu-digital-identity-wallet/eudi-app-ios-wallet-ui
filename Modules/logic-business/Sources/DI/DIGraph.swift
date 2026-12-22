/*
 * Copyright (c) 2026 European Commission
 *
 * Licensed under the EUPL, Version 1.2 or - as soon they will be approved by the European
 * Commission - subsequent versions of the EUPL (the "Licence"); You may not use this work
 * except in compliance with the Licence.
 *
 * You may obtain a copy of the Licence at:
 * https://joinup.ec.europa.eu/software/page/eupl
 *
 * Unless required by applicable law or agreed to in writing, software distributed under
 * the Licence is distributed on an "AS IS" basis, WITHOUT WARRANTIES OR CONDITIONS OF
 * ANY KIND, either express or implied. See the Licence for the specific language
 * governing permissions and limitations under the Licence.
 */
import Swinject

/// The dependency container. Swinject does not allow it to be used from several threads at once, so it belongs to the main
/// actor.
public protocol DIGraphType {
  @MainActor var resolver: Resolver { get }
  @MainActor var assembler: Assembler { get }
  @MainActor func lazyLoad(with assemblies: [Assembly])
}

@MainActor
public final class DIGraph: DIGraphType {

  public let assembler: Assembler

  public var resolver: Resolver {
    assembler.resolver
  }

  private init() {
    self.assembler = Assembler()
  }

  public func lazyLoad(with assemblies: [Assembly]) {
    self.assembler.apply(assemblies: assemblies)
  }
}

public extension DIGraph {
  static let shared: DIGraphType = DIGraph()
}
